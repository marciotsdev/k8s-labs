# service-principal-rbac

Exemplo de estudo: como um pipeline de CI/CD (Azure DevOps, por exemplo) autentica
contra o Azure via **Service Principal** e recebe só o escopo mínimo de RBAC
necessário — não Contributor na subscription inteira.

## Conceito

- **Service Principal** é a identidade que uma aplicação/pipeline usa pra se
  autenticar no Azure, em vez de um usuário humano. Tecnicamente é a dupla
  App Registration (o "aplicativo" no Entra ID) + Service Principal (a
  instância usada em runtime, o que o Azure AD realmente reconhece em
  tempo de autenticação).
- **RBAC (`principalType: ServicePrincipal`)**: ao conceder uma role a um SP,
  é importante declarar `principalType` explicitamente — o Azure às vezes
  falha de forma intermitente em resolver o tipo do principal logo após a
  criação do SP, porque a replicação do Entra ID ainda não propagou. Isso é
  avisado na própria documentação da Microsoft sobre Bicep RBAC.
- **Escopo mínimo**: os dois exemplos usam uma role de **dados** (`Storage
  Blob Data Contributor`) sobre um recurso específico, não uma role de
  **gestão** (`Contributor`) na subscription inteira — é o erro mais comum
  de pipelines de CI/CD reais (dar privilégio de gestão quando só precisa de
  acesso a dados).

## Bicep vs. Terraform — diferença real de capability

- **Bicep/ARM não cria o Service Principal em si.** Criação de objetos do
  Entra ID (App Registration, Service Principal) é Microsoft Graph, não ARM
  — Bicep só cobre isso via uma extensão ainda em preview (Microsoft Graph
  Bicep). Por isso `main.bicep` aqui assume que o SP já existe (criado via
  `az ad sp create-for-rbac` ou outro meio) e só cuida do RBAC.
- **Terraform tem um provider dedicado (`azuread`)** que cria o App
  Registration, o Service Principal e o client secret — cobertura completa
  num só lugar. `main.tf` aqui faz isso de ponta a ponta.

## Arquivos

- `main.bicep` — concede RBAC a um SP já existente, via o módulo AVM
  `avm/res/authorization/role-assignment/rg-scope` (referência ao registry
  público — há também uma cópia local em `../../bicep-avm-modules/` só pra
  leitura do código-fonte do módulo).
- `main.tf` — cria o SP (azuread) + concede RBAC (azurerm) de ponta a ponta.

Nenhum dos dois foi aplicado de verdade contra uma subscription Azure real —
são material de estudo/referência, consistente com a decisão de não usar
Azure real neste lab (ver memória `azure-interview-prep-iac`).
