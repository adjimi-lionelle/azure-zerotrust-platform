# Domaine du tenant
data "azuread_domains" "default" {
  only_initial = true
}

locals {
  domain = data.azuread_domains.default.domains[0].domain_name
  team = {
    dev   = { display = "Dev Ibai",       group = "grp-zt-dev" }
    ops   = { display = "Ops Ibai",       group = "grp-zt-ops" }
    audit = { display = "Auditrice Ibai", group = "grp-zt-audit" }
  }
}

resource "random_password" "team" {
  for_each = local.team

  length   = 20
  special  = true
}

resource "azuread_user" "team" {
  for_each              = local.team
  user_principal_name   = "${each.key}.ibai@${local.domain}"
  display_name          = each.value.display
  password              = random_password.team[each.key].result
  force_password_change = true
}

resource "azuread_group" "team" {
  for_each         = local.team
  display_name     = each.value.group
  security_enabled = true

  members          = [azuread_user.team[each.key].object_id]
}

# --- Rôle personnalisé : exploiter les VM sans pouvoir les créer ni les supprimer
resource "azurerm_role_definition" "vm_operator" {
  name        = "VM Operator (${var.prefix})"
  scope       = azurerm_resource_group.rg.id
  description = "Démarrer, redémarrer, arrêter et désallouer les VM"

  permissions {
    actions = [
      "Microsoft.Resources/subscriptions/resourceGroups/read",
      "Microsoft.Compute/virtualMachines/read",
      "Microsoft.Compute/virtualMachines/instanceView/read",
      "Microsoft.Compute/virtualMachines/start/action",
      "Microsoft.Compute/virtualMachines/restart/action",

      "Microsoft.Compute/virtualMachines/powerOff/action",
      "Microsoft.Compute/virtualMachines/deallocate/action",
    ]
  }

  assignable_scopes = [azurerm_resource_group.rg.id]
}

# --- Attributions de rôles (toujours à un GROUPE)
resource "azurerm_role_assignment" "team_reader" {
  for_each             = local.team
  scope                = azurerm_resource_group.rg.id
  role_definition_name = "Reader"
  principal_id         = azuread_group.team[each.key].object_id
  principal_type       = "Group"
}


resource "azurerm_role_assignment" "ops_vm_operator" {
  scope              = azurerm_resource_group.rg.id
  role_definition_id = azurerm_role_definition.vm_operator.role_definition_resource_id
  principal_id       = azuread_group.team["ops"].object_id
  principal_type     = "Group"
}

resource "azurerm_role_assignment" "dev_aks_user" {
  scope                = azurerm_kubernetes_cluster.aks.id
  role_definition_name = "Azure Kubernetes Service Cluster User Role"
  principal_id         = azuread_group.team["dev"].object_id
  principal_type       = "Group"
}

resource "azurerm_role_assignment" "dev_aks_ns_writer" {

  scope                = "${azurerm_kubernetes_cluster.aks.id}/namespaces/ibai"
  role_definition_name = "Azure Kubernetes Service RBAC Writer"
  principal_id         = azuread_group.team["dev"].object_id
  principal_type       = "Group"
}