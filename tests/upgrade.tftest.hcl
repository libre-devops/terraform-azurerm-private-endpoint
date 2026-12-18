# Upgrade guard: a call written for 5.0.0 (no new inputs) must plan exactly what 5.0.0 planned, so an
# upgrade does not rename, move or replace existing endpoints, NICs, zone groups or ASGs. The expected
# values below are what 5.0.0 plans for these inputs. The azurerm provider is mocked.
#   terraform init -backend=false && terraform test

mock_provider "azurerm" {}

variables {
  resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001"
  location          = "uksouth"
  tags              = { Environment = "tst" }

  private_dns_zone_ids = {
    blob  = "/subscriptions/0000/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net"
    vault = "/subscriptions/0000/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"
  }

  private_endpoints = {
    kv = {
      subnet_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
      private_service_connection = {
        private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
        subresource_names              = ["vault"]
      }
      private_dns_zone_group = {
        private_dns_zone_ids = ["/subscriptions/0000/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"]
      }
    }
    blob = {
      subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
      auto_dns_zone_group = true
      create_asg          = true
      private_service_connection = {
        private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/stldoukstst001"
        subresource_names              = ["blob"]
      }
    }
    alias = {
      subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
      auto_dns_zone_group = true
      private_service_connection = {
        private_connection_resource_alias = "kv-partner.00000000-0000-0000-0000-000000000000.uksouth.azure.privatelinkservice"
        subresource_names                 = ["vault"]
      }
    }
    manual = {
      subnet_id                     = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
      name                          = "pep-partner-sql"
      custom_network_interface_name = "nic-partner-sql"
      private_service_connection = {
        name                           = "conn-partner-sql"
        is_manual_connection           = true
        private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg-partner/providers/Microsoft.Sql/servers/sql-partner"
        subresource_names              = ["sqlServer"]
        request_message                = "Platform team endpoint."
      }
    }
    pls = {
      subnet_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
      private_service_connection = {
        private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/privateLinkServices/pl-ldo-uks-tst-001"
        is_private_link_service        = true
      }
      ip_configurations = [
        { name = "static", private_ip_address = "10.1.1.20" },
      ]
    }
  }
}

run "a_5_0_0_call_plans_the_same" {
  command = plan

  assert {
    condition = {
      for k, p in azurerm_private_endpoint.this : k => [p.name, p.custom_network_interface_name, p.location, p.resource_group_name, p.private_service_connection[0].name]
      } == {
      alias  = ["pep-vault-alias", "nic-pep-vault-alias", "uksouth", "rg-ldo-uks-tst-001", "pvsc-pep-vault-alias"]
      blob   = ["pep-blob-stldoukstst001", "nic-pep-blob-stldoukstst001", "uksouth", "rg-ldo-uks-tst-001", "pvsc-pep-blob-stldoukstst001"]
      kv     = ["pep-vault-kv-ldo-uks-tst-001", "nic-pep-vault-kv-ldo-uks-tst-001", "uksouth", "rg-ldo-uks-tst-001", "pvsc-pep-vault-kv-ldo-uks-tst-001"]
      manual = ["pep-partner-sql", "nic-partner-sql", "uksouth", "rg-ldo-uks-tst-001", "conn-partner-sql"]
      pls    = ["pep-svc-pl-ldo-uks-tst-001", "nic-pep-svc-pl-ldo-uks-tst-001", "uksouth", "rg-ldo-uks-tst-001", "pvsc-pep-svc-pl-ldo-uks-tst-001"]
    }
    error_message = "Names, NIC names, location, resource group and connection names should be what 5.0.0 planned."
  }

  assert {
    condition     = alltrue([for p in values(azurerm_private_endpoint.this) : p.tags == tomap({ Environment = "tst" })])
    error_message = "Tags should be the module tags, as in 5.0.0."
  }

  assert {
    condition = {
      for k, p in azurerm_private_endpoint.this : k => [for g in p.private_dns_zone_group : { name = g.name, ids = g.private_dns_zone_ids }]
      } == {
      alias  = [{ name = "default", ids = tolist(["/subscriptions/0000/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"]) }]
      blob   = [{ name = "default", ids = tolist(["/subscriptions/0000/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net"]) }]
      kv     = [{ name = "default", ids = tolist(["/subscriptions/0000/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"]) }]
      manual = []
      pls    = []
    }
    error_message = "Zone groups should be what 5.0.0 planned: explicit, subresource map (alias included), none for manual and PLS."
  }

  assert {
    condition     = azurerm_private_endpoint.this["manual"].private_service_connection[0].request_message == "Platform team endpoint." && azurerm_private_endpoint.this["pls"].private_service_connection[0].subresource_names == null
    error_message = "Request message and PLS subresource handling should be unchanged."
  }

  assert {
    condition     = azurerm_private_endpoint.this["pls"].ip_configuration[0].private_ip_address == "10.1.1.20"
    error_message = "Static IP configurations should be unchanged."
  }

  assert {
    condition     = keys(azurerm_application_security_group.this) == ["blob"] && azurerm_application_security_group.this["blob"].name == "asg-pep-blob-stldoukstst001" && azurerm_application_security_group.this["blob"].location == "uksouth" && azurerm_application_security_group.this["blob"].tags == tomap({ Environment = "tst" })
    error_message = "The created ASG should keep its address, name, location and tags."
  }

  assert {
    condition     = keys(azurerm_private_endpoint_application_security_group_association.this) == ["blob"]
    error_message = "The create_asg association should keep its address."
  }
}
