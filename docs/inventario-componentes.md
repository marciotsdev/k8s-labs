# Inventário real de componentes — k8s-labs

> Levantado originalmente em 2026-11-25 a partir do estado declarado em `terraform/*.tfvars`,
> `ansible/inventory/*.ini` e `manifests/` + `gitops-manifests/`, validado contra o cluster vivo
> no mesmo dia. **Atualizado em 2026-12-11** com tudo que mudou desde a última revisão (02/12):
> crise de disco físico e reconstrução completa do `k8s-ci` (06-09/12), Tekton Chains+Cosign,
> Kyverno, cluster `k8s-tools` novo, Argo CD estendido pra multi-cluster, Keycloak (em validação
> final), recuperação do Forgejo/Backstage.
> Serve de base factual para os diagramas de arquitetura e fluxo de entrega.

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
- **2026-12-11**: Integração Backstage↔Keycloak (OIDC) — backend e frontend prontos e buildados,
  validação final (sync + login real) pendente pra próxima sessão. Dois bugs reais de
  infraestrutura achados e corrigidos no caminho: a Task de build do Backstage nunca carregava
  `app-config.production.yaml` (afetava qualquer config só declarada lá, inclusive auth e
  catálogo), e o `failurePolicy: Fail` padrão do Kyverno bloqueava criação de pods no cluster
  inteiro sempre que o admission controller ficava momentaneamente indisponível (corrigido pra
  `Ignore`).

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
| postgres-shared-1 | 2032 | .81 | 2 | 3GB | 30GB | data02-thin | Postgres HA (Patroni+etcd), standalone — nunca afetado pela crise |
| postgres-shared-2 | 2033 | .82 | 2 | 3GB | 30GB | data02-thin | Postgres HA (Patroni+etcd), standalone |
| postgres-shared-3 | 2034 | .83 | 2 | 3GB | 30GB | data02-thin | Postgres HA (Patroni+etcd) + HAProxy, standalone |
| k8s-backstage-cp | 2022 | .71 | 4 | 8GB | 50GB | DATA | k3s server — Backstage, Argo CD, Crossplane — nunca afetado pela crise |
| k8s-backstage-w1 | 2026 | .75 | 4 | 8GB | 50GB | DATA | k3s agent |
| k8s-backstage-w2 | 2027 | .76 | 4 | 8GB | 50GB | DATA | k3s agent |
| k8s-backstage-w3 | 2029 | .78 | 4 | 8GB | 50GB | DATA | k3s agent (multi-stage) |
| **k8s-tools-cp** | **2036** | **.85** | 4 | 8GB | 50GB | DATA | k3s server — **novo (2026-12-10)**, ferramentas de plataforma (Keycloak, futuro Grafana/Prometheus/Kiali) |
| **k8s-tools-w1** | **2037** | **.86** | 4 | 8GB | 50GB | DATA | k3s agent |
| **k8s-tools-w2** | **2038** | **.87** | 4 | 8GB | 50GB | DATA | k3s agent |
| semaphore-ui | 2025 | .74 | 2 | 4GB | 40GB | data02-thin | Orquestração Ansible/Terraform (standalone) |
| ministack | 2007 | .56 | 4 | 4GB | 40GB | **DATA** | Emulador AWS local (standalone) — recriada do zero 2026-12-08 |
| floci-az | 2030 | .79 | 4 | 4GB | 40GB | data02-thin | Emulador Azure local (standalone) |
| wazuh | 2031 | .80 | 8 | 12GB | 100GB | data02-thin | SIEM — Manager+Indexer+Dashboard (standalone) |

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
  do rebuild do `k8s-ci`, só percebido ao acessar a app de verdade). **Integração SSO com Keycloak
  em andamento** (ver seção do k8s-tools) — backend (`auth.providers.oidc`) e frontend (tela de
  login com opção Keycloak, New Frontend System) prontos e buildados, falta validar login real.
- **Crossplane** — confirmado **intacto** (nunca precisou de rebuild). Core + `function-patch-and-transform`
  + providers (`provider-aws-s3`/`dynamodb`/`family-aws`/`http`). Dois lados implementados e
  validados: `XS3Bucket` (AWS/MiniStack) e `XCosmosDatabase` (Azure/floci-az via `provider-http`).
- **kube-bench** (CronJobs) — audita este cluster (cópia separada da do k8s-ci).
- **Multi-stage**: namespaces `dev/qa/stage/prod` + isolamento por estágio.
- **App `test-app`** (`gitops-manifests/apps/test-app/base/`): Deployment + Service.

## 4. Cluster `k8s-tools` (platform-tools) — NOVO, ferramentas de plataforma compartilhadas

Criado em 2026-12-10 (`terraform/platform-tools/`, `ansible/platform-tools.yml`) — motivado pelo
planejamento do Keycloak: serviço de identidade é compartilhado, não específico de uma app, cabe
melhor num cluster de plataforma à parte em vez de dentro do k8s-backstage. k3s puro via
`ansible/roles/k3s-cluster` (CNI default Flannel por enquanto — decisão sobre Cilium adiada pra
quando a próxima ferramenta real for instalada; **sem necessidade de ClusterMesh**, toda
comunicação cross-cluster deste lab já usa `Service LoadBalancer`/IP de nó na LAN plana). Registrado
no Argo CD como cluster externo.

- **Keycloak** (Helm, `bitnami/keycloak` 25.2.0 — imagem movida pro registry `bitnamilegacy` pela
  Bitnami em 2025, override necessário). Banco no Postgres HA compartilhado (role/database
  `keycloak` criados a mão via `psql`, sem automação Ansible). Exposto via `Service LoadBalancer`
  HTTP puro (mesmo padrão do Forgejo), porta `8880` (porta `80` default colide com o Traefik do
  próprio k3s). `http://192.168.15.85:8880`. Realm `backstage`, Client confidential `backstage`
  criados via API Admin. **Status: funcional, validação do login via Backstage pendente**.

## 5. VMs standalone (fora de qualquer cluster k3s)

| VM | Papel | Observação |
|---|---|---|
| semaphore-ui | UI de execução Ansible/Terraform | Deliberadamente fora de qualquer automação que ela mesma dispare |
| ministack | Emulador AWS (Lambda/SQS/DynamoDB/S3) | Alvo real do Crossplane (`XS3Bucket`), validado. Recriada do zero 2026-12-08 (crise de disco), role Ansible reaplicada 2026-12-10 |
| floci-az | Emulador Azure (API de dados do Cosmos DB) | Alvo real do Crossplane (`XCosmosDatabase` via `provider-http`), validado |
| wazuh | SIEM — Manager+Indexer+Dashboard v4.14 | Agente Ansible em todos os hosts do lab (incl. os 4 nós novos do k8s-ci); SCA ativo, substituiu o Lynis (decomissionado 2026-12-06) |
| postgres-shared-1/2/3 | Postgres HA compartilhado (Patroni+etcd+HAProxy) | Forgejo + Keycloak; Backstage continua isolado no Postgres dele |

## 6. Pendente / planejado (não implementado ainda)

- **Validar o login real via Keycloak** no Backstage (sync do Argo CD + teste no navegador) —
  código pronto, falta só esse passo.
- **Decidir se remove o provider `guest`** do Backstage depois do Keycloak validado (hoje mantido
  como fallback).
- **Migrar Backstage pro Postgres HA compartilhado** — ainda isolado no Postgres dele próprio.
- **APIM open source** (Kong/APISIX/Tyk/KrakenD cotados) — planejamento de estudo iniciado em
  2026-12-11, nenhuma decisão de produto ou escopo (quais APIs ficariam atrás dele) tomada ainda.
- **Grafana + Prometheus + Kiali** — planejados pro `k8s-tools`, não implementados.
- **Velero** (backup/snapshot, integração nativa com snapshots do Longhorn).
- **cert-manager** — automatizar TLS do Ingress (hoje autoassinado manual onde existe Ingress;
  a maioria dos serviços do lab usa `Service LoadBalancer` HTTP puro, sem TLS nenhum).
- **Decidir Cilium no k8s-tools** — adiado pra quando a próxima ferramenta real for instalada lá.

## 7. Fora de escopo deste levantamento

Validado o essencial (nós, namespaces, Applications, CronJobs, PipelineRuns, StorageClasses,
Secrets de credencial) via SSH/kubectl ao longo de 2026-11-25 a 2026-12-11. Não verificado em
detalhe: versões exatas de todos os Helm charts instalados além dos citados, estado interno de
cada Pod além do que já foi listado acima.
