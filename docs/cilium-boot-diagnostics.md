# Diagnóstico de boot do Cilium — trilha de monitoramento

> Nasceu do incidente real de 2026-12-11: o host Proxmox ficou ~13h30 desligado (`stopall`/
> `startall`, não foi crash) e, ao religar as 18 VMs simultaneamente, o `cilium-operator` perdeu a
> eleição de líder por timeout contra o apiserver, o `clustermesh-apiserver` ficou presos em
> `Unknown`, e praticamente todo pod dos três clusters entrou em `CreateContainerError`/`Unknown`
> em cascata. Cada seção abaixo ensina um ângulo diferente de "o que observar" da próxima vez que o
> ambiente subir do zero, pra separar rápido o que é só ruído normal de boot do que é bug de
> verdade. **Atualizado em 2026-12-17** com o item 7 — incidente real de containerd travado
> cronicamente (dias, não só o boot) no `k8s-ci-cp`, 42 pods quebrados ao mesmo tempo, fix via
> `systemctl restart k3s` no node afetado.

## 0. O problema que estamos resolvendo

Ligar 18 VMs ao mesmo tempo num host único gera uma rajada de requisições simultâneas contra o
`kube-apiserver` de cada cluster (todo kubelet, todo controller, todo operator tentando se
reconectar/reautenticar de uma vez) e, ao mesmo tempo, uma rajada de I/O no disco físico (etcd,
containerd, todos os processos lendo/escrevendo junto). O sintoma mais visível (`cilium-operator`
em `CrashLoopBackOff`, `clustermesh-apiserver` em `Unknown`) é só a ponta — a causa real pode estar
em três lugares diferentes, e cada um tem um comando específico pra confirmar:

1. O **apiserver** está saturado (fila de requisições cheia).
2. O **etcd** está lento (I/O de disco, não CPU).
3. O **host físico** está em tempestade de I/O (não é nem apiserver nem etcd, é o disco mesmo).

Sem medir, as três parecem a mesma coisa de fora ("tudo lento, tudo dando timeout"). Com as métricas
certas, cada uma tem uma assinatura diferente.

## 1. Fila de requisições do apiserver

**O que é**: o `kube-apiserver` tem um limite de quantas requisições processa *ao mesmo tempo*
(`--max-requests-inflight`, default 400 pra mutating e 200 pra readonly). Acima disso, novas
requisições esperam na fila ou são rejeitadas com `429 Too Many Requests` — é exatamente esse tipo
de rejeição que faz o `cilium-operator` (e qualquer outro controller fazendo leader election) levar
`context deadline exceeded` tentando renovar o lease.

**Por que acontece no boot**: cada um dos ~4-8 nós de cada cluster, ao subir, faz uma rajada de
chamadas (`kubelet` reportando status, `kube-proxy`/CNI reconciliando, todo `Deployment`/`DaemonSet`
tentando reagendar seus pods) — isso é inerente a Kubernetes, não é bug; o problema é quando o
volume ultrapassa o limite configurado.

**Ver de verdade**:
```bash
watch -n1 "kubectl --context k8s-tools get --raw /metrics | grep -E 'apiserver_current_inflight_requests|apiserver_request_total' | grep -v '\"watch\"'"
```
Repara na métrica `apiserver_current_inflight_requests` — se ela ficar perto do limite (400/200)
por mais de alguns segundos durante o boot, é esse o sintoma. `apiserver_request_total` mostra o
total acumulado por verbo/recurso, útil pra ver *qual* tipo de chamada está dominando (normalmente
`LIST`/`WATCH` de `pods`/`nodes` logo no início).

## 2. Latência do etcd (gargalo mais comum por trás da fila do apiserver)

**O que é**: toda escrita no Kubernetes passa pelo `etcd` antes do apiserver responder "ok" pro
cliente — se o `etcd` demora pra confirmar (geralmente porque o disco físico está devagar, não CPU),
o apiserver fica com requisições "penduradas" esperando, e é isso que enche a fila do item 1.

**Ver de verdade**:
```bash
kubectl --context k8s-tools get --raw /metrics | grep etcd_request_duration_seconds_count
```
Roda uma vez **antes** do boot pesado (ou logo que o cluster volta) e de novo alguns minutos
depois — se os _buckets_ de maior duração (`le="1"`, `le="2.5"`, etc.) crescerem desproporcionalmente
rápido em relação aos de menor duração, confirma que o `etcd` é o gargalo real, não o apiserver em
si.

## 3. A eleição de líder do `cilium-operator`, ao vivo

**O que é**: como só pode existir um `cilium-operator` ativo por cluster (mesmo rodando várias
réplicas), eles disputam um `Lease` no `kube-system` via leader election — o vencedor renova esse
lease periodicamente; se uma renovação falha (porque o apiserver está saturado, item 1), o processo
se mata (`Leader election lost, shutting down`) e outro assume.

**Por que isso importa aqui**: foi exatamente esse log que apareceu no incidente de 11/12 — não é
um crash aleatório, é o próprio mecanismo de segurança do Kubernetes funcionando (evitar dois
operators ativos ao mesmo tempo), só que disparado com frequência alta demais por causa da
saturação do apiserver.

**Ver de verdade**:
```bash
kubectl --context k8s-tools -n kube-system logs -f deployment/cilium-operator | grep -i --line-buffered "lease\|leader\|election\|deadline"
```
Se essa linha aparecer repetidamente em um intervalo curto (segundos, não minutos) durante o boot, é
o sinal mais direto de saturação do apiserver acontecendo *agora*.

## 4. I/O e CPU do host físico

**O que é**: isso mede a causa mais "de baixo nível" possível — o hardware em si, antes de qualquer
camada do Kubernetes. `vmstat` mostra, a cada intervalo, quantos processos estão esperando CPU (`r`)
e qual fração do tempo a CPU passou esperando I/O terminar (`wa`).

**Por que importa**: se `wa` estiver alto (acima de ~20-30%) e `r` estiver bem acima do número de
vCPUs da VM, é a "tempestade de I/O" catalogada neste projeto desde 2026-12-02 — o sintoma raiz é o
disco físico, não um bug de configuração em nenhuma camada acima.

**Ver de verdade**:
```bash
ssh ubuntu@192.168.15.85 'vmstat 2 60'
```
(repete trocando o IP pra comparar nós diferentes — `192.168.15.70` é o `k8s-ci-cp`, `192.168.15.71`
é o `k8s-backstage-cp`). Cada linha é uma amostra de 2 segundos, 60 amostras = 2 minutos de boot.

## 5. Nodes e eventos, lado a lado, em tempo real

**O que é**: dois streams complementares — um mostra o resultado agregado (nó ficou `Ready`), o
outro mostra o processo bruto que leva até lá (toda tentativa de criar/destruir sandbox, toda falha
de pull de imagem).

**Ver de verdade** (dois terminais separados):
```bash
kubectl --context k8s-tools get nodes -w
```
```bash
kubectl --context k8s-tools get events -A --watch
```
Comparar os dois lado a lado mostra a ordem real dos acontecimentos — por exemplo, se os eventos de
`FailedCreatePodSandBox` pararam bem antes do nó virar `Ready`, ou se continuaram por mais um tempo
depois (sinal de sandboxes zumbis presos, outro padrão já catalogado neste projeto).

## 6. Registrar tudo com timestamp, pra analisar depois sem precisar ficar olhando ao vivo

**Por que**: durante um boot real, é fácil perder o momento exato em que algo quebrou se você está
olhando 4-5 terminais diferentes ao mesmo tempo. Gravar com timestamp deixa reconstruir a timeline
depois, com calma.

**Rodar**:
```bash
ssh ubuntu@192.168.15.85 'sudo journalctl -u k3s -f -o short-iso' | tee ~/k3s-boot-$(date +%Y%m%d-%H%M).log
```

## 7. Containerd com reserva de nome travada (sintoma crônico, sobrevive a reboots)

**O que é**: diferente dos itens 1-4 (que são sobre volume/latência durante a rajada do boot em
si), esse é um sintoma de um `containerd` que ficou com **reservas de nome de sandbox/container
vazadas** — toda tentativa de criar um pod gera um nome determinístico (`<pod>_<namespace>_<uid>_
<tentativa>`); se uma tentativa trava sem limpar sua própria reserva, a *próxima* tentativa falha
achando que o nome "já está em uso por outro processo em andamento", mesmo não havendo nenhum
processo rodando de verdade. Isso se manifesta como `CreateContainerError`/`CrashLoopBackOff` com
`context deadline exceeded` ou `failed to reserve sandbox/container name ... is reserved for
<hash>` — e o `<hash>` muda a cada tentativa nova, confirmando que não é sempre o mesmo processo
"dono" do nome, é o próprio mecanismo de reserva que está com vazamento.

**Por que importa separar isso dos itens 1-4**: é um sintoma *de nó* (containerd de uma VM
específica), não do cluster inteiro — só o node afetado mostra esse padrão, os outros nodes do
mesmo cluster continuam normais. E não é transitório: já foi visto sobrevivendo **5 a 7 dias**
(contagem de `RESTARTS` acumulada desde que o pod foi criado, não desde o boot de hoje) até alguém
notar e agir.

**Ver de verdade, achado real de 2026-12-17**:
```bash
kubectl --context k8s-ci get pods -A --no-headers | grep -v "Running\|Completed"
```
Se aparecerem dezenas de pods de componentes **sem relação nenhuma entre si** (Longhorn, Hubble,
Kyverno, Falco, `local-path-provisioner`, Forgejo) todos quebrados ao mesmo tempo, e
```bash
kubectl --context k8s-ci describe pod <um-desses> -n <namespace> | tail -15
```
mostra o padrão "is reserved for `<hash>`" mudando a cada evento mais recente (não parado num
único hash antigo), é esse sintoma — containerd do node, não bug de nenhuma dessas ferramentas.

**Pista enganosa que pode aparecer junto**: `kubectl rollout restart` de algum Deployment pode
falhar com `etcdserver: failed to insert row: database is locked` (k3s usa SQLite embarcado por
padrão, não etcd real) — isso parece um lock permanente, mas geralmente é só o mesmo containerd
sobrecarregado atrasando a escrita. Confirmar com o item 1 deste doc
(`apiserver_current_inflight_requests`) antes de assumir que é algo mais sério — se a fila estiver
baixa, a API em si está saudável, só o containerd do node é que está travado.

**Fix**: como o k3s roda o `containerd` **embutido no próprio processo** (não existe um
`containerd.service` separado pra reiniciar), a única forma de reiniciar o containerd é reiniciar
o `k3s` inteiro no node afetado:
```bash
ssh ubuntu@<ip-do-node> "sudo systemctl restart k3s"
```
Isso derruba a API server do cluster por alguns segundos (afeta todos os nodes brevemente), mas
destrava o containerd. Esperar uns 10-15 minutos depois — a maioria dos pods se recupera sozinha
conforme o containerd volta a responder dentro do prazo (visto na prática: 42 → 37 → 35 → 33 → 30
→ 25 → 3 → 0 pods quebrados ao longo de ~15 minutos, sem mais nenhuma ação).

**Se sobrar algum pod preso mesmo depois da espera**: só aí forçar a recriação do sandbox
individual:
```bash
kubectl --context k8s-ci delete pod <nome> -n <namespace> --force --grace-period=0
```
Mas dar a chance de recuperação natural primeiro — vários "zumbis" aparentes eram só lentos pra se
recuperar sozinhos, não travados de verdade (achado real: de 4 pods ainda quebrados numa checagem,
3 se recuperaram sozinhos nos minutos seguintes sem nenhuma ação, só 1 precisou do `--force`).

**Efeito em cascata a esperar**: componentes com dependência direta de outro pod no mesmo node só
se recuperam DEPOIS da dependência real — ex., os sidecars do CSI do Longhorn
(`csi-provisioner`/`csi-resizer`/`csi-attacher`/`csi-snapshotter`) conectam num socket Unix
exposto pelo container `longhorn-csi-plugin` do mesmo pod; enquanto ele não sobe, os sidecars
ficam retry-ando `dial unix /csi/csi.sock: connection refused` -- isso é esperado, não é um bug
separado, só espera a dependência real resolver primeiro.

## Como interpretar o conjunto

Nenhum desses comandos sozinho prova a causa — eles se completam:

- Item 1 alto + item 2 normal → apiserver realmente saturado por volume de chamadas, não por etcd
  lento (ex.: rajada legítima de kubelets reconectando).
- Item 1 alto + item 2 também alto → etcd é o gargalo real, apiserver só está refletindo isso.
- Item 4 (`wa` alto) explicando os itens 1 e 2 → o disco físico do host é a causa raiz de tudo,
  afetando etcd e indiretamente o apiserver.
- Item 3 aparecendo isolado, sem os outros estarem saturados → suspeitar de outra causa (rede entre
  o `cilium-operator` e o apiserver, não volume/I/O) — nesse caso, investigar separado.
- Item 1 baixo (fila do apiserver normal) + pods quebrados concentrados num **único node**, com o
  padrão "is reserved for `<hash>`" do item 7 → não é saturação de cluster, é containerd travado
  especificamente naquele node — `systemctl restart k3s` só nele, não precisa mexer no resto.
