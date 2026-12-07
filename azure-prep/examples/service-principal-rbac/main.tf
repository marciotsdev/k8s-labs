# Exemplo de estudo: cria um Service Principal (App Registration + SP) via o
# provider `azuread` e concede RBAC via `azurerm_role_assignment`.
#
# Diferente do Bicep, o Terraform TEM um provider dedicado pra Entra ID
# (azuread) -- cobre o gap que o Bicep só resolve com uma extensão em preview
# (Microsoft Graph Bicep). Por isso aqui a criação do SP é só Terraform puro,
# sem precisar do Azure CLI como passo externo.

terraform {
  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

provider "azuread" {}
provider "azurerm" {
  features {}
}

variable "sp_display_name" {
  type        = string
  default     = "sp-ci-pipeline"
  description = "Nome de exibição do Service Principal no Entra ID."
}

variable "scope_resource_id" {
  type        = string
  description = "Resource ID do escopo onde a role é concedida (ex. uma Storage Account específica, não a subscription inteira)."
}

# App Registration -- o "aplicativo" propriamente dito no Entra ID.
resource "azuread_application" "pipeline" {
  display_name = var.sp_display_name
}

# Service Principal -- a identidade de fato usada em runtime (o appId sozinho
# não autentica nada; é o SP vinculado ao app que o Azure AD reconhece).
resource "azuread_service_principal" "pipeline" {
  client_id = azuread_application.pipeline.client_id
}

# Client secret -- equivalente ao `--skip-assignment` + secret gerado pelo
# `az ad sp create-for-rbac`. Em produção isso vai direto pro Key Vault
# (External Secrets Operator ou equivalente), nunca em state puro sem
# criptografia de backend.
resource "azuread_application_password" "pipeline" {
  application_id = azuread_application.pipeline.id
  display_name   = "terraform-managed"
}

# RBAC -- escopo mínimo (role de dados num recurso específico), não
# Contributor na subscription. principal_type é inferido automaticamente pelo
# azurerm quando o principal_id é de um Service Principal, mas o
# skip_service_principal_aad_check existe justamente pro mesmo problema de
# propagação do Entra ID citado no exemplo Bicep equivalente (main.bicep).
resource "azurerm_role_assignment" "pipeline_storage_access" {
  scope                            = var.scope_resource_id
  role_definition_name             = "Storage Blob Data Contributor"
  principal_id                     = azuread_service_principal.pipeline.object_id
  skip_service_principal_aad_check = true
}

output "service_principal_object_id" {
  value = azuread_service_principal.pipeline.object_id
}

output "application_client_id" {
  value = azuread_application.pipeline.client_id
}
