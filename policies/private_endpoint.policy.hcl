# DNS for private endpoints, so that clients use the private address. In an HCP Terraform or Terraform
# Enterprise policy set this checks every azurerm_private_endpoint in a plan that connects to an Azure
# service without manual approval, whichever module or resource block it comes from.
policy {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.0.0, < 6.0.0"
    }
  }
}

resource_policy "azurerm_private_endpoint" "dns_zone_group_attached" {
  enforcement_level = "advisory"

  # Endpoints to an Azure service. A private link service takes no subresource_names and has no
  # privatelink zone, and a manual connection usually leads to somebody else's service.
  filter = core::anytrue([
    for connection in attrs.private_service_connection : connection.subresource_names != null ? core::length(connection.subresource_names) > 0 : false
    if connection.is_manual_connection == false
  ])

  enforce {
    condition     = core::length(attrs.private_dns_zone_group) > 0
    error_message = "Give the endpoint a private_dns_zone_group, so that clients resolve the service to its private address and not the public one. Ignore this if Azure Policy adds the group, if DNS is handled elsewhere, or if the target has no privatelink zone."
  }
}
