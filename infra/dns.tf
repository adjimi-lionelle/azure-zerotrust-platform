resource "azurerm_dns_zone" "main" {
  name                = "passresto.cm"
  resource_group_name = azurerm_resource_group.rg.name
  tags                = var.tags
}

resource "azurerm_dns_a_record" "root" {
  name                = "@"
  zone_name           = azurerm_dns_zone.main.name
  resource_group_name = azurerm_resource_group.rg.name
  ttl                 = 300
  records             = [var.gateway_public_ip]
}

resource "azurerm_dns_cname_record" "www" {
  name                = "www"
  zone_name           = azurerm_dns_zone.main.name
  resource_group_name = azurerm_resource_group.rg.name
  ttl                 = 300
  record              = "passresto.cm"
}