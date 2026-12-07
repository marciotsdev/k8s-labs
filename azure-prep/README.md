# azure-prep

Material de referência pra estudo de IaC em Azure (vaga com requisitos de networking, storage,
Azure Monitor, Log Analytics, Bicep, Terraform, IAM, Entra ID e RBAC, usando Azure DevOps).

Não é código de produção do k8s-labs — é referência pra ler, adaptar e eventualmente simular
localmente (ex. contra o floci-az), sem usar uma subscription Azure real.

## bicep-avm-modules/

Snapshot parcial (sparse checkout) do [Azure/bicep-registry-modules](https://github.com/Azure/bicep-registry-modules)
(Azure Verified Modules — padrão oficial de módulos Bicep da Microsoft), clonado em 2026-12-06.
Sem histórico git (removido de propósito pra não aninhar um repo dentro do outro) — é só o
snapshot do momento do clone. Para atualizar, repetir o clone esparso com as mesmas pastas.

Módulos trazidos:
- `avm/res/network/virtual-network` — rede (VNet, subnets, peering)
- `avm/res/storage/storage-account` — storage account (blob/file/queue/table service)
- `avm/res/operational-insights/workspace` — Log Analytics Workspace
- `avm/res/authorization/role-assignment` — RBAC (role assignment em escopo de RG/sub/MG)
- `avm/res/network/application-gateway-web-application-firewall-policy` — WAF Policy (Application
  Gateway), trazido em 2026-12-07

## terraform-avm-virtualnetwork/

Clone completo (repo pequeno, não é monorepo) do
[Azure/terraform-azurerm-avm-res-network-virtualnetwork](https://github.com/Azure/terraform-azurerm-avm-res-network-virtualnetwork)
(Azure Verified Module de rede em Terraform), clonado em 2026-12-06. Também sem histórico git,
mesmo motivo do acima. Cobre VNet, subnets, peerings, associações de NSG/route table/NAT, e
diagnostic settings (pode apontar pro Log Analytics Workspace) + role assignments (RBAC) no
próprio recurso de rede.

## azurerm-provider-examples/

Snapshot parcial (sparse checkout) do [hashicorp/terraform-provider-azurerm](https://github.com/hashicorp/terraform-provider-azurerm)
(repo do provider oficial, 35k+ commits — não clonado inteiro), clonado em 2026-12-06. Sem
histórico git, mesmo motivo dos acima.

Pastas trazidas:
- `examples/storage` — storage account via recurso direto do provider (não módulo AVM)
- `examples/azure-monitoring` — Azure Monitor (diagnostic settings, alertas)
- `examples/log-analytics` — Log Analytics Workspace via recurso direto do provider

Útil como contraponto aos módulos AVM acima: aqui são recursos `azurerm_*` crus, bom pra entender
o que um módulo abstrai por baixo.

## terraform-avm-waf/

Clone completo do
[Azure/terraform-azurerm-avm-res-network-applicationgatewaywebapplicationfirewallpolicy](https://github.com/Azure/terraform-azurerm-avm-res-network-applicationgatewaywebapplicationfirewallpolicy)
(Azure Verified Module de WAF Policy em Terraform), clonado em 2026-12-07. Sem histórico git,
mesmo motivo dos acima. Cobre regras customizadas e managed rule sets (OWASP CRS) de WAF pra
Application Gateway.

## examples/service-principal-rbac/

Exemplo próprio (não clonado de upstream), escrito em 2026-12-07: como um pipeline de CI/CD
autentica no Azure via Service Principal e recebe RBAC em escopo mínimo (role de dados, não
Contributor). Cobre a diferença real entre Bicep (não cria o SP em si, só concede RBAC a um SP já
existente — criação de objeto do Entra ID não é um recurso ARM) e Terraform (provider `azuread`
cria o SP de ponta a ponta). Ver README próprio na pasta.
