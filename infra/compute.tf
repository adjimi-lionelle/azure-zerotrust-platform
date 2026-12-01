# La table des VM
locals {
  vms = {
    jumpbox = {
      subnet_id  = azurerm_subnet.admin.id
      asg_id     = azurerm_application_security_group.jumpbox.id
      private_ip = "10.0.3.10"
       size       = var.vm_size
    }
    db = {
      subnet_id  = azurerm_subnet.db.id
      asg_id     = azurerm_application_security_group.db.id
      private_ip = "10.0.2.10"
      size       = "Standard_B2ts_v2"
    }
  }
}

# Les cartes réseau (NIC)
resource "azurerm_network_interface" "vm" {
  for_each            = local.vms
  name                = "nic-${var.prefix}-${each.key}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = var.tags

  ip_configuration {
    name                          = "ipconfig1"
    subnet_id                     = each.value.subnet_id
    private_ip_address_allocation = "Static"
    private_ip_address            = each.value.private_ip
  }
}

# Attacher chaque NIC à son ASG
resource "azurerm_network_interface_application_security_group_association" "vm" {
  for_each                      = local.vms
  network_interface_id          = azurerm_network_interface.vm[each.key].id
  application_security_group_id = each.value.asg_id
}

# Les VMs
resource "azurerm_linux_virtual_machine" "vm" {
  for_each              = local.vms
  name                  = "vm-${var.prefix}-${each.key}"
  location              = azurerm_resource_group.rg.location
  resource_group_name   = azurerm_resource_group.rg.name
    size                  = each.value.size
  admin_username        = var.admin_username
  network_interface_ids = [azurerm_network_interface.vm[each.key].id]

  disable_password_authentication = true

  admin_ssh_key {
    username   = var.admin_username
    public_key = file(pathexpand(var.ssh_public_key_path))
  }

  os_disk {
    name                 = "osdisk-${var.prefix}-${each.key}"
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  identity {
    type = "SystemAssigned"
  }

  boot_diagnostics {}

  tags = var.tags
}

# Azure Bastion
resource "azurerm_public_ip" "bastion" {
  count               = var.bastion_enabled ? 1 : 0
  name                = "pip-${var.prefix}-bastion"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_bastion_host" "bastion" {
  count               = var.bastion_enabled ? 1 : 0
  name                = "bas-${var.prefix}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "Basic"
  tags                = var.tags

  ip_configuration {
    name                 = "ipconfig1"
    subnet_id            = azurerm_subnet.bastion.id
    public_ip_address_id = azurerm_public_ip.bastion[0].id
  }
}