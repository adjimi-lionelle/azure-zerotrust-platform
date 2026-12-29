locals {
  ssh_ports   = ["22", "*"]
  any_sources = ["*", "Internet", "0.0.0.0/0"]
  rule        = "Microsoft.Network/networkSecurityGroups/securityRules"
}

# Régions autorisées
resource "azurerm_resource_group_policy_assignment" "locations" {
  name                 = "zt-allowed-locations"
  resource_group_id    = azurerm_resource_group.rg.id
  policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/e56962a6-4747-49cd-b67b-bf8b01975c4c"
  parameters           = jsonencode({ listOfAllowedLocations = { value = [var.location] } })
}

# Pas d'IP publique sur les cartes réseau
resource "azurerm_resource_group_policy_assignment" "no_public_ip" {
  name                 = "zt-no-nic-public-ip"
  resource_group_id    = azurerm_resource_group.rg.id
  policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/83a86a26-fd1f-447c-b59d-e51f44264114"
}

# Tag "project" : audit sans blocage
resource "azurerm_resource_group_policy_assignment" "tag_project" {
  name                 = "zt-require-tag"
  resource_group_id    = azurerm_resource_group.rg.id
  policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/871b6d14-10aa-478d-b590-94f262ecfa99"
  parameters           = jsonencode({ tagName = { value = "project" } })
  enforce              = false
}

# Stratégie personnalisée : SSH jamais ouvert à Internet
resource "azurerm_policy_definition" "no_open_ssh" {
  name         = "zt-deny-ssh-internet"
  display_name = "Interdire SSH ouvert à Internet"
  policy_type  = "Custom"
  mode         = "All"

  policy_rule = jsonencode({
    if = {
      anyOf = [
        { allOf = [
          { field = "type", equals = local.rule },
          { field = "${local.rule}/access", equals = "Allow" },
          { field = "${local.rule}/direction", equals = "Inbound" },
          { field = "${local.rule}/destinationPortRange", in = local.ssh_ports },
          { field = "${local.rule}/sourceAddressPrefix", in = local.any_sources }
        ] },
        { allOf = [
          { field = "type", equals = "Microsoft.Network/networkSecurityGroups" },
          { count = {
              field = "${local.rule}[*]"
              where = { allOf = [
                { field = "${local.rule}[*].access", equals = "Allow" },
                { field = "${local.rule}[*].direction", equals = "Inbound" },
                { field = "${local.rule}[*].destinationPortRange", in = local.ssh_ports },
                { field = "${local.rule}[*].sourceAddressPrefix", in = local.any_sources }
              ] }
            }, greater = 0 }
        ] }
      ]
    }
    then = { effect = "deny" }
  })
}

resource "azurerm_resource_group_policy_assignment" "no_open_ssh" {
  name                 = "zt-deny-ssh-internet"
  resource_group_id    = azurerm_resource_group.rg.id
  policy_definition_id = azurerm_policy_definition.no_open_ssh.id
}

# Budget sur tout l'abonnement (les nœuds AKS sont dans le groupe MC_)
resource "azurerm_consumption_budget_subscription" "monthly" {
  name            = "budget-zt"
  subscription_id = "/subscriptions/${var.subscription_id}"
  amount          = 20
  time_grain      = "Monthly"

  time_period {
    start_date = "2026-12-01T00:00:00Z" # 1er jour du mois de l'apply
  }

  dynamic "notification" {
    for_each = [50, 80, 100]
    content {
      threshold      = notification.value
      operator       = "GreaterThanOrEqualTo"
      contact_emails = [var.alert_email]
    }
  }
}