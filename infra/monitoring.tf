# Espace central des journaux, avec un plafond quotidien pour limiter les coûts
resource "azurerm_log_analytics_workspace" "logs" {
  name                = "log-${var.prefix}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = 0.5
  tags                = var.tags
}

# Container Insights : ce qu'on collecte sur AKS (sans kube-system, trop bavard)
resource "azurerm_monitor_data_collection_rule" "aks" {
  name                = "dcr-${var.prefix}-aks"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  kind                = "Linux"
  tags                = var.tags

  destinations {
    log_analytics {
      name                  = "logs"
      workspace_resource_id = azurerm_log_analytics_workspace.logs.id
    }
  }

  data_flow {
    streams      = ["Microsoft-ContainerInsights-Group-Default"]
    destinations = ["logs"]
  }

  data_sources {
    extension {
      name           = "ContainerInsightsExtension"
      extension_name = "ContainerInsights"
      streams        = ["Microsoft-ContainerInsights-Group-Default"]
      extension_json = jsonencode({
        dataCollectionSettings = {
          interval               = "5m"
          namespaceFilteringMode = "Exclude"
          namespaces             = ["kube-system"]
          enableContainerLogV2   = true
        }
      })
    }
  }
}

resource "azurerm_monitor_data_collection_rule_association" "aks" {
  name                    = "ContainerInsightsExtension"
  target_resource_id      = azurerm_kubernetes_cluster.aks.id
  data_collection_rule_id = azurerm_monitor_data_collection_rule.aks.id
}

# Qui a lu quel secret ? Journal d'audit du Key Vault
resource "azurerm_monitor_diagnostic_setting" "kv" {
  name                       = "kv-audit"
  target_resource_id         = azurerm_key_vault.kv.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.logs.id

  enabled_log {
    category = "AuditEvent"
  }
}

# Destinataire des alertes
resource "azurerm_monitor_action_group" "email" {
  name                = "ag-${var.prefix}-email"
  resource_group_name = azurerm_resource_group.rg.name
  short_name          = "ztalertes"
  tags                = var.tags

  email_receiver {
    name          = "admin"
    email_address = var.alert_email
  }
}

# Alertes nœuds : CPU et mémoire au-dessus de 80 % pendant 15 minutes
resource "azurerm_monitor_metric_alert" "nodes" {
  for_each = {
    cpu     = "node_cpu_usage_percentage"
    memoire = "node_memory_working_set_percentage"
  }

  name                = "alerte-aks-${each.key}"
  resource_group_name = azurerm_resource_group.rg.name
  scopes              = [azurerm_kubernetes_cluster.aks.id]
  description         = "Nœuds AKS : ${each.key} > 80 %"
  severity            = 2
  frequency           = "PT5M"
  window_size         = "PT15M"
  tags                = var.tags

  criteria {
    metric_namespace = "Microsoft.ContainerService/managedClusters"
    metric_name      = each.value
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 80
  }

  action {
    action_group_id = azurerm_monitor_action_group.email.id
  }
}

# Alerte pods : 3 redémarrages ou plus en 30 minutes dans le namespace ibai
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "pod_restarts" {
  name                  = "alerte-pods-redemarrages"
  location              = azurerm_resource_group.rg.location
  resource_group_name   = azurerm_resource_group.rg.name
  scopes                = [azurerm_log_analytics_workspace.logs.id]
  description           = "Un pod redémarre en boucle"
  severity              = 2
  evaluation_frequency  = "PT15M"
  window_duration       = "PT30M"
  skip_query_validation = true # la table n'existe qu'après les premières données
  tags                  = var.tags

  criteria {
    query = <<-KQL
      KubePodInventory
      | where Namespace == "ibai"
      | summarize Redemarrages = max(PodRestartCount) - min(PodRestartCount) by Name
      | where Redemarrages >= 3
    KQL

    time_aggregation_method = "Count"
    operator                = "GreaterThan"
    threshold               = 0
  }

  action {
    action_groups = [azurerm_monitor_action_group.email.id]
  }
}