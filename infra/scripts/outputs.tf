output "resource_group_name" {
  description = "Nom du resource group du projet"
  value       = azurerm_resource_group.rg.name
}

output "vnet_id" {
  description = "ID du VNet"
  value       = azurerm_virtual_network.vnet.id
}

output "subnet_ids" {
  description = "IDs des sous-réseaux"
  value = {
    aks     = azurerm_subnet.aks.id
    db      = azurerm_subnet.db.id
    admin   = azurerm_subnet.admin.id
    bastion = azurerm_subnet.bastion.id
  }
}

output "asg_ids" {
  description = "IDs des Application Security Groups"
  value = {
    jumpbox = azurerm_application_security_group.jumpbox.id
    db      = azurerm_application_security_group.db.id
  }
}