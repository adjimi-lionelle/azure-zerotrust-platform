terraform {
  required_version = ">= 1.5"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
  }
}

data "azurerm_client_config" "current" {}

# Configure the Microsoft Azure Provider
provider "azurerm" {
  features {}
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none"

  resource_providers_to_register = [
    "Microsoft.OperationalInsights",
    "Microsoft.Insights",
    "Microsoft.OperationsManagement",
    "Microsoft.AlertsManagement",
    "Microsoft.PolicyInsights",
    "Microsoft.RecoveryServices",
  ]
}

provider "azuread" {}

resource "azurerm_resource_group" "rg" {
  name     = "rg-${var.prefix}-lab"
  location = var.location
  tags     = var.tags
}
