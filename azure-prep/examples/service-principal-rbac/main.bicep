// Exemplo de estudo: concede uma role (RBAC) a um Service Principal já existente.
//
// Importante -- isso NÃO cria o Service Principal em si. Criação de App
// Registration / Service Principal é um objeto do Entra ID (Microsoft Graph),
// não um recurso ARM -- Bicep/ARM não tem esse control plane nativamente (só
// via a extensão experimental "Microsoft Graph Bicep", ainda em preview).
// O jeito real/estável de criar o SP é via Azure CLI ou Terraform (provider
// azuread), fora do Bicep:
//
//   az ad sp create-for-rbac --name "sp-ci-pipeline" --skip-assignment
//
// O comando acima devolve o `appId` e o `password` (client secret) -- o que
// importa pra este módulo é o Object ID do Service Principal resultante
// (`az ad sp show --id <appId> --query id -o tsv`), passado no parâmetro
// `servicePrincipalObjectId` abaixo.
//
// Este arquivo então usa o módulo AVM de role-assignment (escopo Resource
// Group) pra conceder a esse SP só a role mínima necessária -- aqui,
// "Storage Blob Data Contributor" sobre uma Storage Account específica, não
// Contributor na subscription inteira (princípio de menor privilégio, o
// oposto do que um pipeline de CI/CD costuma pedir por preguiça).

targetScope = 'resourceGroup'

@description('Object ID do Service Principal (NÃO o appId/clientId) -- obtido via `az ad sp show --id <appId> --query id -o tsv` depois do `az ad sp create-for-rbac`.')
param servicePrincipalObjectId string

@description('Nome ou ID da role a conceder. Exemplo usa uma role de dados (Storage Blob Data Contributor), não uma role de gestão (Contributor), de propósito.')
param roleDefinitionIdOrName string = 'Storage Blob Data Contributor'

@description('Nome da role assignment (GUID). Gerado automaticamente se omitido.')
param roleAssignmentName string?

// Referência ao módulo AVM público -- versão fixada de propósito (nunca "latest"
// implícito). Localmente também temos uma cópia de leitura em
// ../../bicep-avm-modules/avm/res/authorization/role-assignment/rg-scope/
// só para estudo do código-fonte; em um pipeline real, isso resolve direto do
// registry público da Microsoft, sem precisar vendorizar o módulo no repo.
module servicePrincipalRoleAssignment 'br/public:avm/res/authorization/role-assignment/rg-scope:0.1.0' = {
  name: 'sp-rbac-${uniqueString(servicePrincipalObjectId, roleDefinitionIdOrName)}'
  params: {
    name: roleAssignmentName
    principalId: servicePrincipalObjectId
    principalType: 'ServicePrincipal' // sem isso, o Azure às vezes falha silenciosamente
    // em resolver o tipo do principal logo após a criação do SP (replicação
    // do Entra ID ainda não propagou) -- declarar explícito evita esse
    // "intermittent deployment error" que a própria doc da Microsoft avisa.
    roleDefinitionIdOrName: roleDefinitionIdOrName
    description: 'Acesso de dados do pipeline de CI/CD ao Storage Account -- escopo mínimo, não Contributor.'
  }
}

@description('Resource ID da role assignment criada.')
output roleAssignmentResourceId string = servicePrincipalRoleAssignment.outputs.resourceId
