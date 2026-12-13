# 1. L'identité que GitHub Actions va "emprunter"
resource "azurerm_user_assigned_identity" "github" {
  name                = "id-${var.prefix}-github"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  tags                = var.tags
}

# 2. La règle de confiance : seul ibai-app, branche main, est accepté
resource "azurerm_federated_identity_credential" "github_main" {
  name                      = "github-ibai-app-main"
  user_assigned_identity_id = azurerm_user_assigned_identity.github.id
  issuer                    = "https://token.actions.githubusercontent.com"
  audience                  = ["api://AzureADTokenExchange"]
  subject                   = "repo:adjimi-lionelle@62795655/ibai-app@1481325087:ref:refs/heads/main"

}

# 3. Pousser des images dans l'ACR (et rien d'autre)
resource "azurerm_role_assignment" "github_acr_push" {
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPush"
  principal_id         = azurerm_user_assigned_identity.github.principal_id
}

# 4. Rôle personnalisé : uniquement "az aks command invoke"
resource "azurerm_role_definition" "aks_runcommand" {
  name        = "AKS Run Command (${var.prefix})"
  scope       = azurerm_kubernetes_cluster.aks.id
  description = "Lancer az aks command invoke, rien d'autre"

  permissions {

    actions = [
      "Microsoft.ContainerService/managedClusters/read",
      "Microsoft.ContainerService/managedClusters/runcommand/action",
      "Microsoft.ContainerService/managedclusters/commandResults/read",
    ]
  }

  assignable_scopes = [azurerm_kubernetes_cluster.aks.id]
}

resource "azurerm_role_assignment" "github_aks_runcommand" {
  scope              = azurerm_kubernetes_cluster.aks.id
  role_definition_id = azurerm_role_definition.aks_runcommand.role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.github.principal_id
}


# 5. Dans Kubernetes : écrire uniquement dans le namespace ibai
resource "azurerm_role_assignment" "github_aks_ns_writer" {
  scope                = "${azurerm_kubernetes_cluster.aks.id}/namespaces/ibai"
  role_definition_name = "Azure Kubernetes Service RBAC Writer"
  principal_id         = azurerm_user_assigned_identity.github.principal_id
}

# --- Identité du pod backend (Workload Identity)
resource "azurerm_user_assigned_identity" "backend" {
  name                = "id-${var.prefix}-ibai-backend"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  tags                = var.tags
}

resource "azurerm_federated_identity_credential" "backend" {
  name                      = "aks-ibai-backend"
  user_assigned_identity_id = azurerm_user_assigned_identity.backend.id
  issuer                    = azurerm_kubernetes_cluster.aks.oidc_issuer_url
  audience                  = ["api://AzureADTokenExchange"]
  subject                   = "system:serviceaccount:ibai:ibai-backend"
}


resource "azurerm_role_assignment" "backend_kv_secrets_user" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.backend.principal_id
}