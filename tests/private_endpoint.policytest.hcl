policytest {
  targets = ["private_endpoint.policy.hcl"]
}

# The module with a zone group, given or looked up.
resource "azurerm_private_endpoint" "zone_group_attached" {
  attrs = {
    private_service_connection = [{ is_manual_connection = false, subresource_names = ["blob"] }]
    private_dns_zone_group     = [{ name = "default" }]
  }
}

# The module without one, which its own check warns about too.
resource "azurerm_private_endpoint" "no_zone_group" {
  expect_failure = true
  attrs = {
    private_service_connection = [{ is_manual_connection = false, subresource_names = ["blob"] }]
    private_dns_zone_group     = []
  }
}

# Endpoints that need no privatelink zone are left alone.
resource "azurerm_private_endpoint" "to_a_private_link_service" {
  attrs = {
    private_service_connection = [{ is_manual_connection = false, subresource_names = null }]
    private_dns_zone_group     = []
  }
}

resource "azurerm_private_endpoint" "to_a_private_link_service_with_an_empty_list" {
  attrs = {
    private_service_connection = [{ is_manual_connection = false, subresource_names = [] }]
    private_dns_zone_group     = []
  }
}

resource "azurerm_private_endpoint" "manual_connection" {
  attrs = {
    private_service_connection = [{ is_manual_connection = true, subresource_names = ["blob"] }]
    private_dns_zone_group     = []
  }
}
