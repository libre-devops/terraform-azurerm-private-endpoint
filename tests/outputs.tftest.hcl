# Apply-time tests for the outputs that read computed values (network interface, custom DNS configs,
# zone records, all private IPs). The azurerm provider is mocked, so the apply runs locally with the
# computed values below and nothing is created in Azure.
#   terraform init -backend=false && terraform test

mock_provider "azurerm" {
  mock_resource "azurerm_private_endpoint" {
    defaults = {
      network_interface = [
        { id = "/subscriptions/0000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/networkInterfaces/nic-mock", name = "nic-mock" },
      ]
      custom_dns_configs = [
        { fqdn = "cosmos-ldo-uks-tst-001.documents.azure.com", ip_addresses = ["10.1.1.10"] },
        { fqdn = "cosmos-ldo-uks-tst-001-uksouth.documents.azure.com", ip_addresses = ["10.1.1.11"] },
      ]
      private_dns_zone_configs = [
        {
          id                  = "/subscriptions/0000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/privateEndpoints/pep/privateDnsZoneGroups/default/privateDnsZoneConfigs/documents"
          name                = "documents"
          private_dns_zone_id = "/subscriptions/1111/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.documents.azure.com"
          record_sets = [
            { name = "cosmos-ldo-uks-tst-001", fqdn = "cosmos-ldo-uks-tst-001.privatelink.documents.azure.com", type = "A", ttl = 10, ip_addresses = ["10.1.1.10"] },
            { name = "cosmos-ldo-uks-tst-001-uksouth", fqdn = "cosmos-ldo-uks-tst-001-uksouth.privatelink.documents.azure.com", type = "A", ttl = 10, ip_addresses = ["10.1.1.12"] },
          ]
        },
      ]
    }
  }
}

variables {
  resource_group_id                  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001"
  location                           = "uksouth"
  private_dns_zone_resource_group_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-ldo-uks-hub-dns"

  private_endpoints = {
    cosmos = {
      subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
      auto_dns_zone_group = true
      private_service_connection = {
        private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.DocumentDB/databaseAccounts/cosmos-ldo-uks-tst-001"
        subresource_names              = ["Sql"]
      }
      ip_configurations = [
        { name = "global", private_ip_address = "10.1.1.10", subresource_name = "Sql", member_name = "cosmos-ldo-uks-tst-001" },
      ]
    }
    kv = {
      subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
      dns_zone_group_mode = "policy"
      private_service_connection = {
        private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
        subresource_names              = ["vault"]
      }
    }
  }
}

run "outputs_cover_both_resources_and_computed_values" {
  command = apply

  assert {
    condition     = output.network_interfaces["cosmos"].name == "nic-mock" && output.network_interfaces["kv"].id == "/subscriptions/0000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/networkInterfaces/nic-mock"
    error_message = "network_interfaces should give each endpoint's NIC id and name, policy-mode endpoints included."
  }

  assert {
    condition     = output.custom_dns_configs["cosmos"][1].fqdn == "cosmos-ldo-uks-tst-001-uksouth.documents.azure.com"
    error_message = "custom_dns_configs should give each endpoint's FQDNs and IPs."
  }

  assert {
    # The mock gives the primary address a random value, so it is compared through private_ip_addresses.
    condition     = length(output.private_ip_addresses_all["cosmos"]) == 4 && toset(output.private_ip_addresses_all["cosmos"]) == toset(["10.1.1.10", "10.1.1.11", "10.1.1.12", output.private_ip_addresses["cosmos"]])
    error_message = "private_ip_addresses_all should merge the primary, static, custom DNS and zone record addresses without repeats."
  }

  assert {
    condition     = output.attached_private_dns_zone_ids["cosmos"] == tolist(["/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-ldo-uks-hub-dns/providers/Microsoft.Network/privateDnsZones/privatelink.documents.azure.com"])
    error_message = "attached_private_dns_zone_ids should give the zones in the endpoint's zone group."
  }

  assert {
    condition     = length(output.attached_private_dns_zone_ids["kv"]) == 0
    error_message = "A policy-mode endpoint has no module zone group until Azure Policy adds one."
  }

  assert {
    condition     = output.private_dns_zone_records["cosmos"][0].record_sets[1].ip_addresses == tolist(["10.1.1.12"])
    error_message = "private_dns_zone_records should give the records Azure created."
  }

  assert {
    condition     = length(output.ids) == 2 && length(output.ids_zipmap) == 2 && length(output.private_ip_addresses) == 2
    error_message = "The existing outputs should cover endpoints from both resources."
  }
}
