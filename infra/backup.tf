# Coffre qui contient les sauvegardes (LRS = copie locale, la moins chère)
resource "azurerm_recovery_services_vault" "rsv" {
  name                = "rsv-${var.prefix}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "Standard"
  storage_mode_type   = "LocallyRedundant"
  tags                = var.tags
}

# Quand sauvegarder, et combien de temps garder : tous les jours, 7 jours
resource "azurerm_backup_policy_vm" "daily" {
  name                           = "quotidienne-7j"
  resource_group_name            = azurerm_resource_group.rg.name
  recovery_vault_name            = azurerm_recovery_services_vault.rsv.name
  timezone                       = "Romance Standard Time" # heure de Paris
  instant_restore_retention_days = 1

  backup {
    frequency = "Daily"
    time      = "20:00"
  }

  retention_daily {
    count = 7
  }
}

# Quoi sauvegarder : la VM MySQL
resource "azurerm_backup_protected_vm" "db" {
  resource_group_name = azurerm_resource_group.rg.name
  recovery_vault_name = azurerm_recovery_services_vault.rsv.name
  source_vm_id        = azurerm_linux_virtual_machine.vm["db"].id
  backup_policy_id    = azurerm_backup_policy_vm.daily.id
}