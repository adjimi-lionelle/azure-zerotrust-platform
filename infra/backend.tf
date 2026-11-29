terraform {
  backend "azurerm" {
    resource_group_name  = "rg-tfstate"
    storage_account_name = "sttfstatelio13111"
    container_name       = "tfstate"
    key                  = "zerotrust.tfstate"
    use_azuread_auth     = true
  }
}