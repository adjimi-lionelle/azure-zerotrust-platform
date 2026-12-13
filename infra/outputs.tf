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

output "vm_private_ips" {
  description = "IP privées des VM"
  value       = { for k, nic in azurerm_network_interface.vm : k => nic.private_ip_address }
}

output "acr_name" {
  value = azurerm_container_registry.acr.name
}

output "acr_login_server" {
  value = azurerm_container_registry.acr.login_server
}

output "aks_name" {
  value = azurerm_kubernetes_cluster.aks.name
}

output "dns_name_servers" {
  value = azurerm_dns_zone.main.name_servers
}

output "github_client_id" {
  value = azurerm_user_assigned_identity.github.client_id
}

output "tenant_id" {
  value = data.azurerm_client_config.current.tenant_id
}

output "key_vault_name" {
  value = azurerm_key_vault.kv.name
}

output "team_upns" {
  value = { for k, u in azuread_user.team : k => u.user_principal_name }
}

output "team_passwords" {
  value     = { for k, p in random_password.team : k => p.result }
  sensitive = true
}

output "backend_identity_client_id" {
  value = azurerm_user_assigned_identity.backend.client_id
}