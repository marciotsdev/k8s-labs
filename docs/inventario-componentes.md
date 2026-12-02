# Inventário real de componentes — k8s-labs

> Levantado originalmente em 2026-11-25 a partir do estado declarado em `terraform/*.tfvars`,
> `ansible/inventory/*.ini` e `manifests/` + `gitops-manifests/`, validado contra o cluster vivo
> no mesmo dia. **Atualizado em 2026-12-02** com tudo que mudou desde então: cluster Postgres HA,
> migração do Forgejo pro Postgres, consolidação da role `common`, implementação do Longhorn,
> Cilium ClusterMesh entre os dois clusters e gatilho automático do DAST.
> Serve de base factual para os diagramas de arquitetura e fluxo de entrega.

## 0. Mudanças desde 2026-11-25 (resumo)

- **2026-11-26**: cluster Postgres HA (`postgres-shared-1/2/3`, Patroni+etcd+HAProxy) criado,
  standalone — pausa pontual no roadmap original pra resolver o "Forgejo single-node" antes do
  Velero (backup de banco de arquivo único é frágil, melhor já nascer no Postgres HA).
- **2026-11-29**: Forgejo migrado do SQLite pro Postgres HA. Reinstalado do zero (decisão de lab,
  sem migração automática de dado) — repos `k8s-labs`/`backstage`/`gitops-manifests`/
  `k8s-labs-diagrams` recriados, webhook/mirror/deploy-keys/tokens recriados.
- **2026-11-30**: consolidada a instalação do `qemu-guest-agent` (antes duplicada em 7 roles) numa
  role `common`, reusada via `dependencies` no `meta/main.yml`.
- **2026-12-01**: **Longhorn implementado** no `k8s-ci` — 3º worker (`k8s-ci-w3`) adicionado de
  propósito, disco dedicado (60GB) em cada um dos 3 workers, workspace do Tekton migrado da
  `StorageClass` NFS pra uma baseada em Longhorn (RWX). NFS-Ganesha segue rodando em paralelo
  (decisão explícita de não decomissionar antes de validar o novo por mais tempo). CVE CRITICAL no
  `cross-spawn` do Backstage achada e corrigida durante a validação. CNI do `k8s-ci` trocado de
  Flannel pra **Cilium** (pré-requisito do ClusterMesh abaixo).
- **2026-12-02**: **Cilium ClusterMesh** conectando `k8s-ci` e `k8s-backstage` (identidade única
  via `cluster.id`, `clustermesh-apiserver` exposto via NodePort nos dois lados, CA mismatch
  resolvido com `--allow-mismatching-ca`). Usado pra fechar o **gatilho automático do DAST**:
  Argo CD Notifications (`argocd-notifications-cm`) dispara um webhook pra NodePort do
  EventListener do k8s-ci quando a Application `backstage` sincroniza com sucesso, criando o
  `PipelineRun` do OWASP ZAP sem intervenção manual. Validado de ponta a ponta com um sync real.

## 0b. Achados da validação ao vivo (2026-11-25, histórico)

- Os 2 clusters k3s confirmados `Ready` em todos os nós e os 11 hosts declarados no Terraform
  todos acessíveis via SSH.
- **Achado real**: o CronJob `renovate` estava com `spec.suspend: true` no cluster vivo sem
  declarar isso no repo (drift manual, fora do Git) — **revertido em 2026-11-29**, confirmado
  `suspend: false` e rodando normalmente desde então.
- Wazuh: gotcha de boot a frio (JVM do Indexer disputando com o resto do boot) confirmado
  recorrente em todo boot a frio da VM, não foi acidente isolado — ver [[k8s-labs-next-evolution]].

## 1. Infraestrutura (Proxmox / Terraform) — 15 VMs declaradas

| VM | vm_id | IP | vCPU | RAM | Disco | Datastore | Papel |
|---|---|---|---|---|---|---|---|
| k8s-ci-cp | 2021 | .70 | 4 | 8GB | 80GB | data02-thin | k3s server — Forgejo + Tekton |
| k8s-ci-w1 | 2023 | .72 | 4 | 12GB | 120GB + 60GB (Longhorn) | data02-thin | k3s agent, nó de storage Longhorn |
| k8s-ci-w2 | 2024 | .73 | 4 | 12GB | 120GB + 60GB (Longhorn) | data02-thin | k3s agent, nó de storage Longhorn |
| k8s-ci-w3 | 2035 | .84 | 4 | 12GB | 120GB + 60GB (Longhorn) | data02-thin | k3s agent, adicionado 2026-12-01 só pro Longhorn (numberOfReplicas=3) |
| nfs-ganesha | 2028 | .77 | 2 | 2GB | 40GB | data02-thin | Storage NFS p/ workspace Tekton — **em transição pro Longhorn, não decomissionado ainda** |
| postgres-shared-1 | 2032 | .81 | 2 | 3GB | 30GB | data02-thin | Postgres HA (Patroni+etcd), standalone |
| postgres-shared-2 | 2033 | .82 | 2 | 3GB | 30GB | data02-thin | Postgres HA (Patroni+etcd), standalone |
| postgres-shared-3 | 2034 | .83 | 2 | 3GB | 30GB | data02-thin | Postgres HA (Patroni+etcd) + HAProxy, standalone |
| k8s-backstage-cp | 2022 | .71 | 4 | 8GB | 50GB | DATA | k3s server — Backstage (+Keycloak planejado) |
| k8s-backstage-w1 | 2026 | .75 | 4 | 8GB | 50GB | DATA | k3s agent |
| k8s-backstage-w2 | 2027 | .76 | 4 | 8GB | 50GB | DATA | k3s agent |
| k8s-backstage-w3 | 2029 | .78 | 4 | 8GB | 50GB | DATA | k3s agent (multi-stage) |
| semaphore-ui | 2025 | .74 | 2 | 4GB | 40GB | data02-thin | Orquestração Ansible/Terraform (standalone) |
| ministack | 2007 | .56 | 4 | 4GB | 40GB | data02-thin | Emulador AWS local (standalone) |
| floci-az | 2030 | .79 | 4 | 4GB | 40GB | data02-thin | Emulador Azure local (standalone) |
| wazuh | 2031 | .80 | 8 | 12GB | 100GB | data02-thin | SIEM — Manager+Indexer+Dashboard (standalone) |

**Desprovisionado** (não existe mais, código só na tag git): `k8s-labs-cp/w1/w2`
(2018-2020, .67-.69) — cluster de estudo original "5 pilares", destruído em 2026-11-17,
tag `archive/k8s-labs-5-pilares-2026-11-17`.

## 2. Cluster `k8s-ci` (platform-ci) — CI/CD

k3s via `ansible/roles/k3s-cluster`, gVisor habilitado (Tasks test/sast/sca; **não**
no build-buildah, incompatível). 3 workers desde 2026-12-01 (`role: worker` nos 3). CNI
**Cilium** (substituiu Flannel em 2026-12-01, pré-requisito do ClusterMesh com o k8s-backstage —
ver `manifests/platform-ci/cilium/values.yaml`). Conteúdo declarado em `manifests/platform-ci/`:

- **Forgejo** (Helm, `forgejo/values.yaml`) — repositório git + registry de imagens. **Backend
  Postgres desde 2026-11-29** (cluster HA compartilhado, via HAProxy `192.168.15.81:5000`) — antes
  SQLite single-node. Instância recriada do zero na migração (sem dado histórico preservado, decisão
  de lab).
- **Tekton Pipelines + Triggers + Dashboard** (`tekton/pipelines-release.yaml`,
  `triggers-release.yaml`, `dashboard-release.yaml`).
- **EventListener + TriggerBinding/Templates** (`tekton/shared/`,
  `tekton/backstage-pipeline/trigger-template.yaml`, `tekton/iac-scan/trigger-template.yaml`).
- **Pipeline `backstage-pipeline`**: test → sast (Semgrep) → build (Buildah) →
  sca (Trivy) → sbom (Syft) → image-scan (Trivy) — Tasks efêmeras, não serviços. Toolchain nativo
  (gcc/g++/make/python3) instalado e purgado dentro do `build` (achado 2026-11-30: módulos nativos
  do backstage voltaram a exigir compilação real, não só binário pré-compilado).
- **Pipeline `iac-scan`**: Checkov — dispara por push no repo de infra (k8s-labs),
  não no repo do app.
- **Pipeline `dast-scan`**: OWASP ZAP baseline — **gatilho automático desde 2026-12-02**
  (Trigger `argocd-dast-trigger` + `TriggerTemplate dast-scan-template`, disparado via webhook do
  Argo CD Notifications do k8s-backstage, roteado através do Cilium ClusterMesh). EventListener
  exposto via `NodePort` (`192.168.15.70:31395`, porta pode variar em reinstalação).
- **Renovate** (CronJob) — só fala HTTP com o Forgejo (token de um usuário bot `renovate-bot`
  dedicado, recriado em 2026-11-29 via API admin, sem login interativo). Rodando normalmente.
- **kube-bench** (CronJobs x3, suspenso) — audita o control plane/kubelet deste cluster.
- **Pruner** (CronJob) — limpeza de PipelineRuns antigos.
- **RuntimeClass gVisor**.
- **Storage do workspace Tekton (`shared-data`), em transição (2026-12-01)**:
  - `StorageClass longhorn-tekton` (Longhorn, `ReadWriteMany` via Share Manager/NFS-Ganesha
    interno automático, `numberOfReplicas=3`) — **ativa nos dois `TriggerTemplate`s hoje**.
  - `StorageClass nfs-tekton` (csi-driver-nfs → VM `nfs-ganesha`) — mantida no repo, não usada
    pelos pipelines ativos, só decomissionada depois de validar o Longhorn com mais carga/tempo.
- **Longhorn** (Helm, `longhorn/values.yaml`, chart 1.13.0) — storage distribuído/replicado entre
  `k8s-ci-w1/w2/w3` (disco dedicado `/var/lib/longhorn` em cada um, via roles `nfs-client` +
  `longhorn-disk`). Control-plane roda o `longhorn-manager` mas nunca é nó de storage
  (`createDefaultDiskLabeledNodes`, sem o label nele).

## 3. Cluster `k8s-backstage` (platform-backstage) — GitOps/Apps

k3s via `ansible/roles/k3s-cluster`, CNI **Cilium** (substituiu Flannel em 2026-11-23,
necessário pra `NetworkPolicy` real). Registry insecure apontando pro Forgejo
(`192.168.15.70:3000`). Conteúdo declarado em `manifests/platform-backstage/` +
repo `gitops-manifests` (consumido via Argo CD):

- **Argo CD** (`argocd/install.yaml`).
- **Applications**: `application-backstage`, `application-test-app`,
  `application-multi-stage-namespaces`, `application-multi-stage-isolation` — todas `Synced`/`Healthy`
  (confirmado após a migração do Forgejo, incluindo reautenticação das credenciais de leitura dos
  repos recriados).
- **Argo CD Image Updater** (CRD `ImageUpdater` v1alpha1) — write-back via Git/SSH
  (`imageupdater-backstage.yaml`, método `git:secret:` com deploy key SSH porta 2222). Credencial
  de **leitura de registry** (`forgejo-registry-credentials`, Secret próprio neste cluster/namespace
  `argocd`, separado do homônimo no `k8s-ci`) precisou ser recriada após a migração do Forgejo —
  achado: o client do registry fica cacheado em memória no Pod do controller, precisa reiniciar o
  Pod pra pegar um Secret novo, não só recriar o Secret.
- **Backstage**: ainda no Postgres próprio dele dentro deste cluster (Deployment+PVC), **não
  migrado** pro cluster Postgres HA compartilhado — migração fica pra depois, sem data definida.
- **kube-bench** (CronJobs) — audita este cluster (cópia separada da do k8s-ci).
- **Multi-stage**: namespaces `dev/qa/stage/prod` + isolamento por estágio
  (`ResourceQuota`/`LimitRange`/`NetworkPolicy`), validado com testes de rede reais.
- **App `test-app`** (`gitops-manifests/apps/test-app/base/`): Deployment + Service.

## 4. VMs standalone (fora de qualquer cluster k3s)

| VM | Papel | Observação |
|---|---|---|
| semaphore-ui | UI de execução Ansible/Terraform | Deliberadamente fora de qualquer automação que ela mesma dispare |
| ministack | Emulador AWS (Lambda/SQS/DynamoDB/S3) | Alvo de validação do Crossplane (MiniStack provider, **ainda não implementado**) |
| floci-az | Emulador Azure | Bloqueado pro Crossplane oficial (providers Upjet só falam ARM real) — alternativa `provider-http` avaliada, pendente docs da API |
| wazuh | SIEM — Manager+Indexer+Dashboard v4.14 | Agente Ansible em todos os hosts do lab; SCA ativo (vai substituir o Lynis após validação) |
| nfs-ganesha | Storage NFS pro workspace Tekton | Em transição pro Longhorn — ver seção 2. Não decomissionada ainda. |
| postgres-shared-1/2/3 | Postgres HA compartilhado (Patroni+etcd+HAProxy) | Hoje só o Forgejo migrado; Backstage e futuro Keycloak ficam pra depois |

## 5. Pendente / planejado (não implementado ainda)

- **Decomissionar NFS-Ganesha** — só depois de validar o Longhorn com carga real/mais tempo
  (mesmo padrão de sequenciamento já usado com Wazuh SCA vs Lynis).
- **Migrar Backstage pro Postgres HA compartilhado** — Forgejo já migrado, Backstage continua
  isolado no Postgres dele próprio.
- **Crossplane** — decidido co-localizar com Argo CD em `k8s-backstage` (mecanismo de
  sync-wave Claim→Secret→Deployment); nada instalado ainda.
- **Keycloak** — SSO do Backstage; não instalado.
- **Namespace `platform-tools`** em `k8s-ci` (Renovate + kube-bench) — planejado em
  2026-11-24, sem `NetworkPolicy`/gVisor por decisão explícita, não implementado.
- **Ordem seguinte do roadmap** (gatilho do DAST fechado em 2026-12-02): Crossplane (ver seção
  acima) → **Velero** (backup/snapshot, integração nativa com snapshots do Longhorn) → Wazuh SCA
  (já implementado, falta só validar contra o baseline do Lynis) → Kyverno enforcement →
  Prometheus/Grafana → cert-manager → Falco.
- **Lynis** — ainda ativo via Ansible/Semaphore em todos os hosts; só será desligado
  depois de validar o SCA do Wazuh contra o baseline (62/100).

## 6. Fora de escopo deste levantamento

Validado o essencial (nós, namespaces, Applications, CronJobs, PipelineRuns, StorageClasses,
Secrets de credencial) via SSH/kubectl ao longo de 2026-11-25 a 2026-12-01. Não verificado em
detalhe: versões exatas de todos os Helm charts instalados além dos citados, estado interno de
cada Pod além do que já foi listado acima.
