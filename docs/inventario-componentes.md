# Inventário real de componentes — k8s-labs

> Levantado originalmente em 2026-11-25 a partir do estado declarado em `terraform/*.tfvars`,
> `ansible/inventory/*.ini` e `manifests/` + `gitops-manifests/`, validado contra o cluster vivo
> no mesmo dia. **Atualizado em 2026-12-17 (3ª revisão do dia)**: higiene de repo — correção do
> alias `mongodb-gravitee-*` remanescente no `hosts-all.ini` e sincronização de commits pendentes
> de sessões anteriores (datastore `DATA`, remoção do `nfs-ganesha`, `cosign.pub`). Revisão
> anterior do mesmo dia: **Infisical implementado**
> (PKI/Certificate Manager + cofre de segredos, `infisical.lab.local`) na VM `docker-standalone`
> — decisão deliberada mesmo com o `infisical-issuer` (ponte pro `cert-manager`) ainda imaturo,
> por valor de portfólio/estudo. Revisão anterior do mesmo dia: **DNS local do lab implementado**
> (CoreDNS, nova VM `docker-standalone`, zona `lab.local`) e **dashboard do Traefik exposto**
> (`IngressRoute`, `traefik.lab.local`). Revisão de 16/12 fechou o item APIM: **Gravitee APIM core**
> (Gateway+Management API+Console+Portal) implementado no `k8s-tools`, com **MongoDB standalone**
> (`mongodb-shared`, 3 VMs fora de qualquer cluster k8s) como backend. Revisão de 15/12
> cobriu **observabilidade centralizada** (Prometheus+Grafana no `k8s-tools`, coletando os 3
> clusters) e **Hubble habilitado nos 3 clusters** (substitui o Kiali do roadmap original). Revisão
> de 14/12 cobriu CNI do `k8s-tools` migrado de Flannel pra Cilium e **SSO completo via Keycloak**
> nas três ferramentas principais do lab (Backstage, Argo CD, Forgejo). Serve de base factual para
> os diagramas de arquitetura e fluxo de entrega.

## 0. Mudanças desde 2026-12-02 (resumo)

- **2026-12-06 a 09**: **crise de disco físico real** no pool `data02-thin` do Proxmox (setores
  ruins confirmados via `qm-img I/O error`) — destruiu as 4 VMs do `k8s-ci` (cp/w1/w2/w3) e a
  `ministack`. **Reconstrução completa do zero**: template cloud-init novo (`9000`, Ubuntu Server
  22.04 oficial, scsi0 nativo), todas as VMs recriadas no datastore `DATA` (saudável, não mais
  `data02-thin`). Tudo que rodava no `k8s-ci` precisou ser reinstalado: k3s, Cilium, Longhorn,
  Forgejo, Tekton Pipelines+Triggers+Dashboard, ClusterMesh com o `k8s-backstage`.
- **2026-12-09**: `nfs-ganesha` decomissionado de vez (via Terraform, não só desligado) — Longhorn
  já validado o suficiente. Forgejo recuperado com achado grande: **Postgres sobrevive com
  metadados intactos, mas o conteúdo git em si (repos) e o registry de containers se perdem** —
  recuperados a partir dos clones locais completos (`k8s-labs`, `backstage`, `gitops-manifests`,
  `k8s-labs-diagrams`), sem perda real de dado. Mirror pro GitHub reconfigurado nos 4.
- **2026-12-10**: **Tekton Chains + Cosign** reinstalado (chave nova, a antiga não é recuperável).
  **Kyverno** instalado — primeira ferramenta gerenciada via **Argo CD estendido pra
  multi-cluster** (registrado `k8s-ci` como cluster externo, `Application` com fonte Helm, padrão
  novo do projeto pra substituir `ssh+helm install` ad-hoc). **Cluster `k8s-tools` criado** (3º
  cluster k3s do lab, ferramentas de plataforma compartilhadas: observability + SSO). **Keycloak**
  instalado no `k8s-tools`. Falco, agente Wazuh e kube-bench reinstalados no `k8s-ci` novo.
  `ministack` reprovisionada (role Ansible reaplicada).
- **2026-12-11**: Integração Backstage↔Keycloak (OIDC) iniciada — backend e frontend buildados,
  validação final pendente. Dois bugs reais de infraestrutura achados e corrigidos no caminho: a
  Task de build do Backstage nunca carregava `app-config.production.yaml` (afetava qualquer config
  só declarada lá, inclusive auth e catálogo), e o `failurePolicy: Fail` padrão do Kyverno
  bloqueava criação de pods no cluster inteiro sempre que o admission controller ficava
  momentaneamente indisponível (corrigido pra `Ignore`). No mesmo dia, **CNI do `k8s-tools`
  migrado de Flannel pra Cilium** (consistência com os outros dois clusters) — migração mais
  acidentada das três feitas no lab, 4 bugs reais em cadeia (agents nunca reiniciados deixando o
  Flannel sobreviver, containerd não injetando o path do CNI mesmo sem gVisor, resíduo de iptables
  do `kube-router` com IPs antigos bloqueando egress, e um pod preso num sandbox zumbi mascarado
  como "Running").
- **2026-12-13/14**: **SSO fechado de ponta a ponta nas três ferramentas principais do lab** —
  Backstage, Argo CD e Forgejo, todos autenticando contra o mesmo Keycloak (realm `backstage`).
  Cada um exigiu um achado real diferente: no Backstage, a tela de login customizada (New Frontend
  System) precisava de uma `ApiRef` OAuth2 criada na mão (não existe uma pronta pra OIDC genérico)
  e do formato certo de `params` no `ApiBlueprint.make` (erro só aparece em runtime, não no build),
  além de `auth.session.secret` nunca ter sido configurado (sem isso, o backend nunca liga o
  middleware de sessão que o fluxo OAuth exige). No Argo CD, o RBAC por e-mail não funcionava
  porque ele só confere a claim `groups` por padrão (precisa de `scopes: [groups, email]`
  explícito). No Forgejo, a integração só é possível via CLI (`forgejo admin auth add-oauth`
  dentro do pod) — não tem API REST pra isso. Conta `marcio` (criada automaticamente no primeiro
  login via cada SSO) promovida a admin no Forgejo.
- **2026-12-15**: **Observabilidade centralizada implementada** (item 5 do roadmap). Kiali
  substituído por **Hubble** (nativo do Cilium, já instalado nos 3 clusters — Kiali exige service
  mesh real pra ter dado, e o Istio já tinha sido descartado por desproporção). Hubble (relay+UI)
  habilitado via `helm upgrade` nos 3 clusters — achado real só no `k8s-backstage`: o certificado
  TLS do `hubble-peer` tinha nascido com a SAN genérica `default` (instalação manual original de
  23/11, antes do `cluster.name` ser retrofitado), corrigido regenerando o Secret + `rollout
  restart` do `cilium-agent`. **Prometheus + Grafana** (`kube-prometheus-stack`) instalados via
  Argo CD no `k8s-tools`, coleta estendida pros outros 2 clusters via `node-exporter` (hostNetwork)
  + `kube-state-metrics` (LoadBalancer) — achado real: `kube-state-metrics` colide com a porta do
  Argo CD Server no `k8s-backstage` (ambos usam 8080 por padrão), corrigido pra porta `8081` só
  nesse cluster.
- **2026-12-16**: **Gravitee APIM implementado** (fecha o item APIM do roadmap, pesquisa de 12/12
  escolheu Gravitee). Só o **core** nesta entrega (Gateway+Management API+Console+Portal), sem o
  GKO (Kubernetes Operator — é cliente do core, não substituto, decisão de escopo). Backend
  **MongoDB standalone** (`mongodb-shared`, 3 VMs, Percona Server for MongoDB 7.0) — decisão
  explícita de não colocar isso dentro de nenhum cluster k8s (seria desproporcional pra guardar só
  metadado de configuração de um Gateway). 16 bugs reais em cadeia no total: 5 no MongoDB
  (cloud-init/dpkg, `pidFilePath` vs unit do systemd, `fork: true` vs `Type=forking`, bool
  explícito em condicional do Ansible, conexão replica-set-aware) e 9 no Gravitee (`analytics`
  aninhado errado, reporter de Elasticsearch próprio do gateway, Secret esquecido no meio do
  fluxo, `authSource` errado, HPA em ciclo vicioso de disputa de CPU, `installation.api.url`
  exigindo hostname — rejeita IP literal, confirmado inspecionando o bytecode da validação direto
  no pod —, e `ui.baseURL`/`portal.baseURL` num `config.json` estático separado da config do
  backend). Validado de ponta a ponta no navegador real: Console e Developer Portal carregando,
  autenticação funcionando.
- **2026-12-17**: **Dashboard do Traefik exposto** (`IngressRoute` reaproveitando o entrypoint
  `websecure` já exposto, sem Service novo) e **DNS local do lab implementado**: nova VM genérica
  `docker-standalone` (fora de qualquer cluster k8s, de propósito — não amarrar a resolução de
  nome do lab à saúde de um cluster, já instável antes neste projeto) rodando **CoreDNS** via
  Docker (`restart: unless-stopped`), zona `lab.local` com round-robin real entre os nós de cada
  Service LoadBalancer. Achado real na criação da VM: o mesmo problema do "Still creating..."
  documentado em `docs/cilium-boot-diagnostics.md` se repetiu aqui (`agent_enabled=true` sem a
  flag `cloudinit_install_agent` — esquecida no primeiro `tfvars` desta VM), contornado instalando
  o `qemu-guest-agent` manualmente via SSH enquanto o `apply` aguardava.
- **2026-12-17 (2ª entrega do dia)**: **Infisical implementado** na `docker-standalone`
  (`infisical.lab.local`, `v0.167.28`, via Docker Compose) — PKI (Certificate Manager) + cofre de
  segredos. Decisão de pesquisa (comparando `step-ca`, EJBCA, Dogtag, OpenXPKI, Boulder, Vault):
  escolhido deliberadamente **mesmo sabendo que o `infisical-issuer`** (ponte pro `cert-manager`
  dos clusters) **é imaturo** (10 estrelas, auth Kubernetes não confirmada) — motivo explícito foi
  valor de portfólio/estudo, não a opção tecnicamente mais segura. VM redimensionada (2 vCPU/3GB →
  4 vCPU/8GB) pra caber; Postgres reaproveitado do `postgres-shared` (mesmo padrão
  Keycloak/Forgejo), sem banco dedicado — evita o dimensionamento oficial pesado
  (2 vCPU/8GB/100GB só pro Postgres, pensado pra empresa real). **Dois achados reais na subida**:
  (1) a role tinha um `--force-recreate` logo depois do primeiro `up -d`, que sempre interrompia a
  migração do banco no meio (arquivo "muda" na 1ª execução por definição) — deixava a trava do
  Knex presa (`infisical_migrations_lock.is_locked=1`), travando todo boot seguinte com
  `Migration table is already locked`; corrigido removendo o `force-recreate` (o `up -d` sozinho já
  recria o que mudou); (2) o próprio ato de `docker restart` manual, feito ainda em diagnóstico
  antes da correção, recriou a mesma trava — a sequência de migrações do Infisical é longa (dezenas
  de passos internos, cada um com lock próprio), interromper no meio sempre deixa presa. Lição:
  depois de destravar, **não mexer mais**, só esperar. (3) **Achado de rede, não de infra**: mesmo
  com `infisical.lab.local` resolvendo certo no CoreDNS, o Windows retornava "não existe" — o
  cliente DNS do Windows manda a consulta em paralelo pro servidor IPv4 configurado *e* pro
  resolvedor IPv6 que o próprio roteador anuncia via Router Advertisement, aceitando a primeira
  resposta que chegar; o roteador responde rápido com NXDOMAIN (não conhece `lab.local`),
  ganhando a corrida às vezes. Corrigido com uma regra NRPT (`Add-DnsClientNrptRule -Namespace
  ".lab.local" -NameServers "192.168.15.91"`, no Windows, como administrador) — fixa só a zona
  `lab.local` no CoreDNS, sem desligar IPv6 nem mexer em mais nada.
- **2026-12-17 (3ª entrega do dia)**: **higiene de repo** — revisão do inventário Ansible achou
  `hosts-all.ini` ainda com os aliases antigos `mongodb-gravitee-1/2/3`, desatualizado em relação
  ao `hosts-mongodb-cluster.ini` (já renomeado pra `mongodb-shared-*` no incidente do dia).
  Corrigido (não afeta a execução real — Ansible conecta pelo `ansible_host`, o alias é só rótulo).
  Na mesma revisão, achado que várias decisões já aplicadas de sessões anteriores nunca tinham sido
  commitadas: o próprio rename do `mongodb-cluster/terraform.tfvars` (+ aumento do disco extra de
  20GB pra 30GB), a migração ao vivo de datastore `data02-thin` → `DATA` (2026-12-08) em
  `postgres-shared-*`, `semaphore-ui`, `floci-az` e `wazuh`, a remoção formal do `nfs-ganesha`
  (2026-12-09) e a chave pública `cosign.pub` do Tekton Chains — todas já refletidas no cluster
  vivo, só faltava o `git commit`. Tabela da seção 1 corrigida pra bater com o `datastore_id` real.

## 0b. Achados da validação ao vivo (histórico, 2026-11-25)

- Os 2 clusters k3s originais confirmados `Ready` em todos os nós.
- **Achado real**: o CronJob `renovate` estava com `spec.suspend: true` no cluster vivo sem
  declarar isso no repo — revertido em 2026-11-29. **Decomissionado de vez em 2026-12-06**
  (rotina equivalente já existe no Semaphore) — não existe mais no `k8s-ci` novo, nunca reinstalado.
- Wazuh: gotcha de boot a frio (JVM do Indexer disputando com o resto do boot) recorrente em todo
  boot a frio da VM — ver [[k8s-labs-next-evolution]].

## 1. Infraestrutura (Proxmox / Terraform) — 18 VMs declaradas

| VM | vm_id | IP | vCPU | RAM | Disco | Datastore | Papel |
|---|---|---|---|---|---|---|---|
| k8s-ci-cp | 2021 | .70 | 4 | 8GB | 80GB | **DATA** | k3s server — Forgejo + Tekton (recriada do zero 2026-12-08) |
| k8s-ci-w1 | 2023 | .72 | 4 | 12GB | 120GB + 60GB (Longhorn) | **DATA** | k3s agent, nó de storage Longhorn |
| k8s-ci-w2 | 2024 | .73 | 4 | 12GB | 120GB + 60GB (Longhorn) | **DATA** | k3s agent, nó de storage Longhorn |
| k8s-ci-w3 | 2035 | .84 | 4 | 12GB | 120GB + 60GB (Longhorn) | **DATA** | k3s agent, nó de storage Longhorn |
| postgres-shared-1 | 2032 | .81 | 2 | 3GB | 30GB | **DATA** | Postgres HA (Patroni+etcd), standalone — nunca afetado pela crise, migrada ao vivo pra DATA em 2026-12-08 |
| postgres-shared-2 | 2033 | .82 | 2 | 3GB | 30GB | **DATA** | Postgres HA (Patroni+etcd), standalone |
| postgres-shared-3 | 2034 | .83 | 2 | 3GB | 30GB | **DATA** | Postgres HA (Patroni+etcd) + HAProxy, standalone |
| k8s-backstage-cp | 2022 | .71 | 4 | 8GB | 50GB | DATA | k3s server — Backstage, Argo CD, Crossplane — nunca afetado pela crise |
| k8s-backstage-w1 | 2026 | .75 | 4 | 8GB | 50GB | DATA | k3s agent |
| k8s-backstage-w2 | 2027 | .76 | 4 | 8GB | 50GB | DATA | k3s agent |
| k8s-backstage-w3 | 2029 | .78 | 4 | 8GB | 50GB | DATA | k3s agent (multi-stage) |
| **k8s-tools-cp** | **2036** | **.85** | 4 | 8GB | 50GB | DATA | k3s server — **novo (2026-12-10)**, ferramentas de plataforma (Keycloak, futuro Grafana/Prometheus/Kiali) |
| **k8s-tools-w1** | **2037** | **.86** | 4 | 8GB | 50GB | DATA | k3s agent |
| **k8s-tools-w2** | **2038** | **.87** | 4 | 8GB | 50GB | DATA | k3s agent |
| semaphore-ui | 2025 | .74 | 2 | 4GB | 40GB | **DATA** | Orquestração Ansible/Terraform (standalone), migrada ao vivo pra DATA em 2026-12-08 |
| ministack | 2007 | .56 | 4 | 4GB | 40GB | **DATA** | Emulador AWS local (standalone) — recriada do zero 2026-12-08 |
| floci-az | 2030 | .79 | 4 | 4GB | 40GB | **DATA** | Emulador Azure local (standalone), migrada ao vivo pra DATA em 2026-12-08 |
| wazuh | 2031 | .80 | 8 | 12GB | 100GB | **DATA** | SIEM — Manager+Indexer+Dashboard (standalone), migrada ao vivo pra DATA em 2026-12-08 |
| **mongodb-shared-1** | **2039** | **.88** | 2 | 3GB | 20GB + 30GB (dados, XFS) | DATA | MongoDB replica set — **novo (2026-12-16)**, backend do Gravitee APIM, standalone |
| **mongodb-shared-2** | **2040** | **.89** | 2 | 3GB | 20GB + 30GB (dados, XFS) | DATA | MongoDB replica set (Primary) |
| **mongodb-shared-3** | **2041** | **.90** | 2 | 3GB | 20GB + 30GB (dados, XFS) | DATA | MongoDB replica set |
| **docker-standalone** | **2042** | **.91** | 2 | 3GB | 30GB | DATA | VM genérica pra Docker — **novo (2026-12-17)**, hoje só o CoreDNS |

**Desprovisionado** (não existe mais, código só na tag git): `k8s-labs-cp/w1/w2` (2018-2020,
.67-.69) — cluster de estudo original "5 pilares", destruído em 2026-11-17, tag
`archive/k8s-labs-5-pilares-2026-11-17`. `nfs-ganesha` (2028/.77) — destruído via Terraform em
2026-12-09, substituído pelo Longhorn.

## 2. Cluster `k8s-ci` (platform-ci) — CI/CD

k3s via `ansible/roles/k3s-cluster`, gVisor habilitado (Tasks test/sast/sca; **não** no
build-buildah, incompatível). 3 workers (`role: worker` nos 3). CNI **Cilium** (pré-requisito do
ClusterMesh com o k8s-backstage). **Cluster inteiro reconstruído do zero em 2026-12-08/09**
(crise de disco físico, ver seção 0) — nada sobrevive da instalação anterior exceto o que foi
reinstalado explicitamente. Conteúdo declarado em `manifests/platform-ci/`:

- **Forgejo** (Helm, `forgejo/values.yaml`, `bitnamilegacy`-style registry não se aplica aqui,
  chart oficial `forgejo-helm/forgejo`) — repositório git + registry de imagens. Backend Postgres
  HA compartilhado (`192.168.15.81:5000`). **Achado grande da reconstrução**: o Postgres
  sobreviveu com metadados intactos (usuários, repos, orgs), mas o conteúdo git em si e o registry
  de containers são perdidos quando o cluster é destruído (ficam no volume do cluster, não no
  banco) — qualquer rebuild futuro precisa recriar repos a partir de clone local + reconfigurar
  mirror/webhooks/deploy-keys do zero. **Autenticação de push**: conta de serviço dedicada
  `git-automation` (não o admin) nos 4 repos principais — token HTTP não funciona pra push nesta
  versão do Forgejo (`forgejo/forgejo:15.0.12-rootless`), só Basic Auth com senha real.
  **SSO via Keycloak validado em 2026-12-14** — fonte de autenticação OAuth2/OIDC registrada via
  CLI (`forgejo admin auth add-oauth`, sem API REST equivalente), client `forgejo` no realm
  `backstage`. Primeiro login via Keycloak cria a conta local automaticamente (testado com o
  usuário `marcio`, depois promovido a admin).
- **Tekton Pipelines + Triggers + Dashboard** (`tekton/pipelines-release.yaml`,
  `triggers-release.yaml`, `dashboard-release.yaml`) — reinstalado 2026-12-09.
- **Tekton Chains + Cosign** (`tekton/chains/`, release oficial sem versão fixada) — assina
  automaticamente qualquer `TaskRun` que emita `IMAGE_URL`/`IMAGE_DIGEST` (a Task `build-buildah`).
  Chave estática (não keyless/Fulcio) — par gerado em 2026-12-10, a chave antiga não é
  recuperável (nunca tocava disco, só existia como Secret no cluster destruído). Chave pública em
  `manifests/platform-ci/chains/cosign.pub`. Validado com `cosign verify`.
- **EventListener + TriggerBinding/Templates** (`tekton/shared/`,
  `tekton/backstage-pipeline/trigger-template.yaml`, `tekton/iac-scan/trigger-template.yaml`).
- **Pipeline `backstage-pipeline`**: test → sast (Semgrep) → sca (Trivy, com exceção documentada
  pra `CVE-2026-139998`/react-router, sem fix compatível com a versão do Backstage) → build
  (Buildah) → sbom (Syft) → image-scan (Trivy). **Achado real 2026-12-11**: o `ENTRYPOINT` da
  imagem final (definido na própria Task, não no Dockerfile) só carregava `app-config.yaml`,
  nunca `app-config.production.yaml` — corrigido pra carregar os dois, como o Dockerfile oficial
  do Backstage sempre fez.
- **Pipeline `iac-scan`**: Checkov — dispara por push no repo de infra (k8s-labs).
- **Pipeline `dast-scan`**: OWASP ZAP baseline — gatilho automático via webhook do Argo CD
  Notifications do k8s-backstage, roteado pelo Cilium ClusterMesh. EventListener exposto via
  `NodePort` — **porta muda a cada reinstalação** (hoje `192.168.15.70:31457`, era `31395` antes
  do rebuild) — conferir sempre via `kubectl --context k8s-ci get svc -A | grep forgejo-listener`
  antes de assumir o valor documentado aqui.
- **kube-bench** (CronJobs x3, suspenso) — reinstalado 2026-12-10, mesmo estado de antes.
- **Falco** (DaemonSet, `falcosecurity/falco` 9.2.2) — reinstalado 2026-12-10, log source do
  Wazuh via hostPath (integração reaplicada depois do agente Wazuh existir nos 4 nós).
- **Kyverno** (core + `kyverno-policies`, baseline de Pod Security Standards em modo `Audit`) —
  **gerenciado via Argo CD** (vive no `k8s-backstage`, destino `k8s-ci` registrado como cluster
  externo), não instalado via SSH como o resto. `failurePolicy: Ignore` (não o default `Fail` do
  chart) — evita que uma instabilidade momentânea do admission controller bloqueie criação de pods
  no cluster inteiro.
- **Pruner** (CronJob) — limpeza de PipelineRuns antigos.
- **RuntimeClass gVisor**.
- **Storage do workspace Tekton (`shared-data`)**: `StorageClass longhorn-tekton` (Longhorn,
  `ReadWriteMany` via Share Manager interno, `numberOfReplicas=3`).
- **Longhorn** (Helm, chart 1.13.0) — storage distribuído entre `k8s-ci-w1/w2/w3`. Control-plane
  roda o `longhorn-manager` mas nunca é nó de storage.
- **Agente Wazuh** — reinstalado nos 4 nós em 2026-12-10 (registros órfãos das VMs destruídas
  removidos do Manager antes de reinstalar).
- **Hubble** (relay + UI, habilitado em 2026-12-15 via `helm upgrade` do Cilium já instalado) —
  mapa de dependência entre serviços + tráfego L3/L7 via eBPF, sem sidecar/mesh.
- **node-exporter** (hostNetwork, porta 9100 em cada node) + **kube-state-metrics** (Deployment,
  `LoadBalancer:8080`) — alvo de scrape do Prometheus central (`k8s-tools`), instalados via
  Argo CD em 2026-12-15.

## 3. Cluster `k8s-backstage` (platform-backstage) — GitOps/Apps/Plataforma

k3s via `ansible/roles/k3s-cluster`, CNI Cilium. **Nunca afetado pela crise de disco físico**
(datastore `DATA` desde sempre). Conteúdo declarado em `manifests/platform-backstage/` + repo
`gitops-manifests` (consumido via Argo CD):

- **Argo CD** (`argocd/install.yaml`) — **estendido pra multi-cluster em 2026-12-10** (decisão:
  consolidar gerenciamento de Helm releases aqui em vez de `ssh+helm install` ad-hoc, no lugar de
  introduzir o Flux CD). Clusters registrados (`argocd cluster list`):
  - `in-cluster` (o próprio k8s-backstage)
  - `k8s-ci` (`https://192.168.15.70:6443`) — hospeda Kyverno
  - `k8s-tools` (`https://192.168.15.85:6443`) — hospeda Keycloak

  **SSO via Keycloak validado em 2026-12-14** (`oidc.config` nativo no `argocd-cm`, sem precisar de
  Dex) — client `argocd` no realm `backstage`, segredo referenciado via
  `$argocd-secret:oidc.keycloak.clientSecret` (nunca em texto puro no ConfigMap). RBAC
  (`argocd-rbac-cm`): `policy.default: role:readonly` pra qualquer autenticado, admin explícito só
  pro e-mail cadastrado — exige `scopes: '[groups, email]'` (por padrão o Argo CD só confere a
  claim `groups` do token, não o e-mail). Testado com sync real de uma Application.
- **Applications**: `application-backstage`, `application-test-app`,
  `application-multi-stage-namespaces`, `application-multi-stage-isolation`, `application-kyverno`,
  `application-kyverno-policies`, `application-keycloak` — as 3 últimas usam fonte **Helm** (não
  `path` de manifests git), primeira vez nesse padrão no projeto.
- **Argo CD Image Updater** — write-back via Git/SSH (deploy key). **Achado real 2026-12-10**: a
  Deploy Key cadastrada no Forgejo pra esse par de chaves se perde toda vez que o Forgejo é
  reinstalado (a chave privada sobrevive local/no cluster, só o cadastro da pública que some) —
  precisa recadastrar via API depois de qualquer reinstall do Forgejo.
- **Backstage**: Deployment+PVC, Postgres próprio (não migrado pro Postgres HA compartilhado).
  **Recuperado em 2026-12-10/11** de um `ImagePullBackOff` de ~3 dias (efeito colateral silencioso
  do rebuild do `k8s-ci`, só percebido ao acessar a app de verdade). **SSO com Keycloak validado de
  ponta a ponta em 2026-12-14** (`auth.providers.oidc` no backend + tela de login customizada no
  New Frontend System) — login real testado no navegador, identidade resolvida (`User Entity:
  marcio`). Provider `guest` ainda mantido como fallback (remover é decisão pendente).
- **Crossplane** — confirmado **intacto** (nunca precisou de rebuild). Core + `function-patch-and-transform`
  + providers (`provider-aws-s3`/`dynamodb`/`family-aws`/`http`). Dois lados implementados e
  validados: `XS3Bucket` (AWS/MiniStack) e `XCosmosDatabase` (Azure/floci-az via `provider-http`).
- **kube-bench** (CronJobs) — audita este cluster (cópia separada da do k8s-ci).
- **Multi-stage**: namespaces `dev/qa/stage/prod` + isolamento por estágio.
- **App `test-app`** (`gitops-manifests/apps/test-app/base/`): Deployment + Service.
- **Hubble** (relay + UI, habilitado em 2026-12-15). **Achado real**: o certificado TLS do
  `hubble-peer` tinha nascido com a SAN genérica `default` (instalação manual original do Cilium em
  23/11, antes do `cluster.name` ser retrofitado em 01/12) — corrigido regenerando o Secret
  `hubble-server-certs` + `rollout restart daemonset/cilium`.
- **node-exporter** (hostNetwork, porta 9100) + **kube-state-metrics** (Deployment,
  `LoadBalancer:8081` — porta `8080` default colide com o próprio Argo CD Server deste cluster) —
  alvo de scrape do Prometheus central (`k8s-tools`), instalados via Argo CD em 2026-12-15.
- **Dashboard do Traefik** (`IngressRoute`, `manifests/platform-backstage/traefik/`, aplicado
  direto via `kubectl`, fora do Argo CD de propósito — é infraestrutura nativa do Traefik/k3s, não
  uma aplicação do cluster) — **novo em 2026-12-17**. O dashboard já vinha habilitado por padrão
  (`--api.dashboard=true`), mas só escutava no entrypoint interno `traefik` (8080), sem nenhum
  `Service` apontando pra ele. Reaproveita o entrypoint `websecure` (443), já exposto no `Service`
  `LoadBalancer` do Traefik, em vez de abrir porta nova. `https://traefik.lab.local`.

## 4. Cluster `k8s-tools` (platform-tools) — NOVO, ferramentas de plataforma compartilhadas

Criado em 2026-12-10 (`terraform/platform-tools/`, `ansible/platform-tools.yml`) — motivado pelo
planejamento do Keycloak: serviço de identidade é compartilhado, não específico de uma app, cabe
melhor num cluster de plataforma à parte em vez de dentro do k8s-backstage. k3s via
`ansible/roles/k3s-cluster`, **CNI Cilium (migrado de Flannel em 2026-12-11)**, por consistência
com os outros dois clusters — **sem necessidade de ClusterMesh**, toda comunicação cross-cluster
deste lab já usa `Service LoadBalancer`/IP de nó na LAN plana. Registrado no Argo CD como cluster
externo.

- **Keycloak** (Helm, `bitnami/keycloak` 25.2.0 — imagem movida pro registry `bitnamilegacy` pela
  Bitnami em 2025, override necessário). Banco no Postgres HA compartilhado (role/database
  `keycloak` criados a mão via `psql`, sem automação Ansible). Exposto via `Service LoadBalancer`
  HTTP puro (mesmo padrão do Forgejo), porta `8880` (porta `80` default colide com o Traefik do
  próprio k3s). `http://192.168.15.85:8880`. Realm `backstage` com 3 clients confidential:
  `backstage`, `argocd`, `forgejo` (um por ferramenta integrada). `KC_CACHE: local` (réplica
  única não precisa de cache distribuído via JGroups — sem isso, todo boot perdia ~20s tentando
  formar cluster com um pod anterior inexistente). **Status: SSO validado de ponta a ponta em
  2026-12-14, nas três ferramentas (ver seções 2 e 3)**.
- **Prometheus + Grafana** (`kube-prometheus-stack`, chart `96.2.2`, instalado em 2026-12-15 via
  Argo CD) — observabilidade centralizada do lab inteiro (item 5 do roadmap). `kubeControllerManager`/
  `kubeScheduler`/`kubeProxy`/`kubeEtcd` desabilitados de propósito (k3s não expõe esses targets no
  formato que o chart assume). Alertmanager desabilitado (sem roteamento de alerta configurado).
  Coleta estendida pros outros 2 clusters via `additionalScrapeConfigs` (`static_configs` com as
  IPs reais da LAN — rede plana, sem ClusterMesh com o k8s-tools, mesmo padrão de consumo do
  Forgejo/Argo CD/Tekton). Grafana `http://192.168.15.85:3000`, Prometheus
  `http://192.168.15.85:9090`, persistência via `local-path` (único StorageClass do cluster, sem
  Longhorn aqui). Validado de ponta a ponta: sync `Healthy`, todos os alvos de scrape `up`.
- **Hubble** (relay + UI, habilitado em 2026-12-15) — instalado desde o dia 1 com `cluster.name`
  correto, sem o bug de certificado que afetou o k8s-backstage.
- **Gravitee APIM** (chart oficial `graviteeio/apim` 4.14.12, instalado via Argo CD em
  2026-12-16) — só o **core** (Gateway+Management API+Console+Portal), sem o GKO (Kubernetes
  Operator, fica pra depois por decisão de escopo). `analytics.type: none` desliga o Elasticsearch
  opcional. Backend: **MongoDB standalone** (`mongodb-shared`, ver seção 5), nunca dentro de
  nenhum cluster k8s. Exposto via `LoadBalancer` em 4 portas: Console
  `http://gravitee.lab.local:8002`, Developer Portal `http://gravitee.lab.local:8003`, Gateway
  `http://gravitee.lab.local:82`, Management API `http://gravitee.lab.local:83`. Hostname
  `gravitee.lab.local` é obrigatório (não IP) — a validação própria do Gravitee
  (`InstallationAccessQueryServiceImpl`, via `com.google.common.net.InternetDomainName` do Guava)
  rejeita IP literal como host; resolvido em 2026-12-16 via entrada manual no `hosts` do navegador
  (provisório), e de vez em 2026-12-17 pelo **CoreDNS do lab** (ver seção 5, zona `lab.local` com
  round-robin pros 3 nós deste cluster). Autenticação padrão `admin`/`admin` (trocar antes de
  qualquer uso real); integração com Keycloak SSO é item pendente. **Status: validado de ponta a
  ponta no navegador real (Console e Developer Portal carregando, autenticação funcionando)**.
  **Incidente real e recuperação (2026-12-17)**: o rename das VMs `mongodb-shared` (ver seção 5)
  destruiu e recriou o replica set do zero, derrubando `api`/`gateway` em crash loop (restarts na
  casa das 80+). Três achados em cadeia até a recuperação completa: (1) `startupProbe` default do
  chart (5min) curto demais pro boot normal (~9min, achado de 16/12) — a chave certa fica em
  `deployment.startupProbe.failureThreshold`, não direto em `api`/`gateway` (1ª tentativa ignorada
  silenciosamente pelo Helm); (2) banco novo = **todos os índices do Mongo recriados pela primeira
  vez** (custo único, dezenas de coleções) — precisou de 30min de margem na sonda só pra essa
  migração; (3) **`ui.ingress.enabled` vem `true` por padrão no chart** (path
  `/console(/.*)?`), gerando `<base href="/console/">` no `index.html` da Console mesmo sem
  Ingress real nenhum — enquanto os arquivos estáticos continuavam servidos na raiz via
  `LoadBalancer` direto, todo JS/CSS/fonte vinha 404 e a página ficava presa no spinner pra
  sempre (`ui.ingress.enabled: false` resolve); (4) a URL que a Console usa pra chamar a
  Management API **não vem de `ui.baseURL`** como se assumiu em 16/12 — vem de um helper
  separado (`api.management.route.url`, via `api.ingress.management.hosts`), que caía no
  domínio de exemplo `apim.example.com` quando não configurado. Confirmado de ponta a ponta:
  Console e Portal carregando completos, autenticados, sem erro de rede.

## 5. VMs standalone (fora de qualquer cluster k3s)

| VM | Papel | Observação |
|---|---|---|
| semaphore-ui | UI de execução Ansible/Terraform | Deliberadamente fora de qualquer automação que ela mesma dispare |
| ministack | Emulador AWS (Lambda/SQS/DynamoDB/S3) | Alvo real do Crossplane (`XS3Bucket`), validado. Recriada do zero 2026-12-08 (crise de disco), role Ansible reaplicada 2026-12-10 |
| floci-az | Emulador Azure (API de dados do Cosmos DB) | Alvo real do Crossplane (`XCosmosDatabase` via `provider-http`), validado |
| wazuh | SIEM — Manager+Indexer+Dashboard v4.14 | Agente Ansible em todos os hosts do lab (incl. os 4 nós novos do k8s-ci); SCA ativo, substituiu o Lynis (decomissionado 2026-12-06) |
| postgres-shared-1/2/3 | Postgres HA compartilhado (Patroni+etcd+HAProxy) | Forgejo + Keycloak; Backstage continua isolado no Postgres dele |
| mongodb-shared-1/2/3 | MongoDB replica set (Percona Server 7.0) | Backend do Gravitee APIM — fora de qualquer cluster k8s de propósito, nomeado "shared" pra não ficar amarrado só ao Gravitee no futuro (novo, 2026-12-16). **Achado real (17/12)**: renomear a chave do `for_each` no Terraform força destruir+recriar o recurso (identidade é a chave do mapa, não o `vm_id`) — as 3 VMs foram recriadas do zero ao renomear de `mongodb-gravitee-*`, exigindo reaplicar a role Ansible inteira |
| docker-standalone | VM genérica pra qualquer serviço via Docker fora de qualquer cluster k8s | **Novo, 2026-12-17**, **redimensionada no mesmo dia** (2 vCPU/3GB → 4 vCPU/8GB pro Infisical). Role `docker-host` (Docker Engine + Compose) separada da role de cada serviço — a mesma VM fica pronta pra hospedar outras coisas sem Terraform/VM nova a cada vez. Ocupantes: **CoreDNS** (zona `lab.local`) e **Infisical** (PKI + cofre de segredos, Postgres reaproveitado do `postgres-shared`). Deliberadamente fora do `k8s-tools`: não amarrar a resolução de nome/segredos do lab inteiro à saúde de um cluster k8s (já tivemos incidentes reais de instabilidade neste projeto — containerd travado, boot-churn, cert do Hubble) |

## 6. Pendente / planejado (não implementado ainda)

- **Decidir se remove o provider `guest`** do Backstage agora que o Keycloak está validado (hoje
  mantido como fallback).
- **Integrar mais ferramentas no SSO**: Tekton Dashboard, Wazuh e Semaphore ainda usam login
  próprio/local — fora do escopo do trabalho de 2026-12-14 (só Backstage, Argo CD e Forgejo).
- **Migrar Backstage pro Postgres HA compartilhado** — ainda isolado no Postgres dele próprio.
- **Gravitee APIM — concluído em 2026-12-16** (core completo, ver seção 4). Pendências
  específicas: (a) **GKO** (Kubernetes Operator) — fica pra uma próxima sessão, decisão de escopo;
  (b) criar a primeira API de teste no Gateway, validando o fluxo completo (Console → publicar API
  → Gateway expõe → chamada real); (c) **integrar no Keycloak SSO**, 4ª ferramenta (mesmo padrão
  já fechado pra Backstage/Argo CD/Forgejo) — hoje só usa o admin local padrão `admin`/`admin`.
- **Velero** (backup/snapshot, integração nativa com snapshots do Longhorn).
- **cert-manager** — automatizar TLS do Ingress (hoje autoassinado manual onde existe Ingress;
  a maioria dos serviços do lab usa `Service LoadBalancer` HTTP puro, sem TLS nenhum). **Decisão
  de 17/12**: a CA vai ser o módulo PKI do **Infisical** (ver seção 5/item DNS abaixo), via
  `infisical-issuer`, mesmo esse sendo imaturo — escolhido por valor de portfólio. Pendências
  concretas: (a) configurar uma CA de verdade dentro do Infisical (Certificate Manager); (b)
  instalar `cert-manager` no `k8s-backstage` (Application já redigida, `application-cert-manager.yaml`,
  não commitada ainda); (c) instalar e validar o `infisical-issuer`; (d) emitir certificado pro
  `backstage.lab.local` e `traefik.lab.local`; (e) importar o certificado raiz da CA no Windows
  (Trusted Root) uma única vez.
- **Dashboard Grafana usando o label `cluster`** — Prometheus+Grafana+Hubble já implementados
  (2026-12-15, ver seções 2/3/4), falta montar/importar um dashboard que compare os 3 clusters
  lado a lado usando o label `cluster` adicionado nos `additionalScrapeConfigs`.
- **DNS local pro lab — implementado e validado em 2026-12-17** (CoreDNS, VM `docker-standalone`,
  zona `lab.local`, ver seção 5). Validado via `dig @192.168.15.91` — `backstage.lab.local` e
  `gravitee.lab.local` resolvendo com round-robin real entre os nós de cada cluster. **Achado
  real**: o container do CoreDNS ficou "zumbi" na primeira tentativa (criado antes do fix do
  `systemd-resolved`, porta nunca de fato publicada mesmo com o `docker ps` mostrando `Up`) —
  resolvido com `docker compose down && up -d` depois da porta 53 estar livre. **Decisão de
  escopo (17/12)**: não apontar o DHCP do roteador pra `192.168.15.91` — isso afetaria a rede
  inteira da casa (celulares, TVs, dispositivos de terceiros), não só as máquinas usadas pro
  laboratório. Fica só por configuração manual, por dispositivo, nas máquinas que realmente
  trabalham no lab. **Atenção**: `.local` é reservado pra mDNS (RFC 6762) — alguns dispositivos
  (macOS/iOS/Android, via Bonjour/mDNS Responder) podem tentar resolver `*.local` por multicast
  antes de consultar o DNS configurado. **Achado real adicional (mesmo dia)**: no Windows, mesmo
  com o DNS IPv4 configurado certo no adaptador, o cliente DNS roda a consulta em paralelo contra
  o resolvedor IPv6 que o próprio roteador anuncia via Router Advertisement e aceita a primeira
  resposta — o roteador responde rápido com "não existe" pra qualquer nome novo em `lab.local`,
  vencendo a corrida às vezes (nomes já em cache continuam parecendo funcionar, mascarando o
  problema). Corrigido com uma regra NRPT (`Add-DnsClientNrptRule -Namespace ".lab.local"
  -NameServers "192.168.15.91"`, requer PowerShell administrador) — relevante repetir em qualquer
  outro dispositivo Windows que for apontado pro CoreDNS no futuro.
- **Avaliar migrar o Semaphore UI pra VM `docker-standalone`** (levantado em 2026-12-17, depois da
  `docker-standalone` já existir pro CoreDNS) — consolidaria mais uma VM. Ressalva técnica: o
  Semaphore hoje é instalado nativamente via `.deb` (não Docker), com uma correção já validada
  (17/11) pra persistência das chaves de criptografia do `config.json` no host remoto; migrar pra
  container exigiria revalidar isso com volume montado, além de resolver o acesso do Semaphore às
  chaves SSH do lab (ele mesmo executa `ansible-playbook` contra o resto do ambiente) de dentro de
  um container. Se for adiante, recapacitar a VM (hoje 2 vCPU/3GB, dimensionada só pro CoreDNS).
  Nenhuma decisão final nem implementação iniciada.
- **Traefik central balanceando entre os 3 clusters** (levantado em 2026-12-17) — um Traefik
  standalone na `docker-standalone` (mesmo padrão do CoreDNS/Infisical), fazendo **TLS passthrough
  via SNI** pro Traefik interno de cada cluster, balanceando de verdade entre os nós de cada um
  (hoje só o `k8s-backstage` roteia de verdade por hostname através do próprio Traefik —
  `k8s-ci` não tem Ingress nenhum ainda, `k8s-tools` expõe tudo por porta direta, não por
  Ingress). Resolveria "um IP só pra lembrar" em vez dos IPs/portas espalhados de cada cluster.
  Nenhuma decisão final nem implementação iniciada — pausado pra priorizar o `cert-manager`/PKI
  no mesmo dia.

## 7. Fora de escopo deste levantamento

Validado o essencial (nós, namespaces, Applications, CronJobs, PipelineRuns, StorageClasses,
Secrets de credencial) via SSH/kubectl ao longo de 2026-11-25 a 2026-12-11. Não verificado em
detalhe: versões exatas de todos os Helm charts instalados além dos citados, estado interno de
cada Pod além do que já foi listado acima.
