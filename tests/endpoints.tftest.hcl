# Plan-time tests for names, application security groups, per-endpoint location and tags, static IP
# configurations and the request message rules. The azurerm provider is mocked.
#   terraform init -backend=false && terraform test

mock_provider "azurerm" {}

variables {
  resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001"
  location          = "uksouth"
  tags              = { Environment = "tst", Owner = "platform" }
  private_endpoints = {}
}

run "long_default_names_are_trimmed_to_the_limits" {
  command = plan

  variables {
    private_endpoints = {
      # 77-character target: pep-sites-<target> is 87 characters, nic-pep-sites-<target> 91.
      long = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        dns_zone_group_mode = "none"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Web/sites/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-bbbbbbbbbbb.ccccccccccc"
          subresource_names              = ["sites"]
        }
      }
      # 54-character target: pep-sites-<target> is exactly 64 characters, so it is kept.
      exact = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        dns_zone_group_mode = "none"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Web/sites/dddddddddddddddddddddddddddddddddddddddddddddddddddddd"
          subresource_names              = ["sites"]
        }
      }
    }
  }

  assert {
    # Cut at 64 lands on a hyphen, which a name cannot end with, so it is cut back to 63.
    condition     = azurerm_private_endpoint.this["long"].name == "pep-sites-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    error_message = "A default endpoint name over 64 characters should be trimmed and end with a letter, digit or underscore."
  }

  assert {
    # Cut at 80 lands on a period, so it is cut back to 79.
    condition     = azurerm_private_endpoint.this["long"].custom_network_interface_name == "nic-pep-sites-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-bbbbbbbbbbb"
    error_message = "A default network interface name over 80 characters should be trimmed and end with a letter, digit or underscore."
  }

  assert {
    condition     = azurerm_private_endpoint.this["exact"].name == "pep-sites-dddddddddddddddddddddddddddddddddddddddddddddddddddddd" && length(azurerm_private_endpoint.this["exact"].name) == 64
    error_message = "A default name of exactly 64 characters should be kept as it is."
  }

  assert {
    condition     = azurerm_private_endpoint.this["long"].private_service_connection[0].name == "pvsc-pep-sites-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    error_message = "The connection name should follow the trimmed endpoint name."
  }
}

run "rejects_two_endpoints_with_the_same_derived_name" {
  command = plan

  variables {
    private_endpoints = {
      kv_hub = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet-hub/subnets/snet-pe"
        dns_zone_group_mode = "none"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
          subresource_names              = ["vault"]
        }
      }
      kv_spoke = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet-spoke/subnets/snet-pe"
        dns_zone_group_mode = "none"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
          subresource_names              = ["vault"]
        }
      }
    }
  }

  expect_failures = [azurerm_private_endpoint.this]
}

run "rejects_duplicate_explicit_names" {
  command = plan

  variables {
    private_endpoints = {
      one = {
        subnet_id                     = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        name                          = "pep-shared"
        custom_network_interface_name = "nic-one"
        dns_zone_group_mode           = "none"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-one"
          subresource_names              = ["vault"]
        }
      }
      two = {
        subnet_id                     = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        name                          = "PEP-SHARED"
        custom_network_interface_name = "nic-two"
        dns_zone_group_mode           = "policy"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-two"
          subresource_names              = ["vault"]
        }
      }
    }
  }

  # Azure names are case-insensitive, and the check spans both endpoint resources.
  expect_failures = [azurerm_private_endpoint.this, azurerm_private_endpoint.policy_dns]
}

run "second_vnet_endpoint_with_its_own_names" {
  command = plan

  variables {
    private_endpoints = {
      kv_hub = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet-hub/subnets/snet-pe"
        dns_zone_group_mode = "none"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
          subresource_names              = ["vault"]
        }
      }
      kv_spoke = {
        subnet_id                     = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet-spoke/subnets/snet-pe"
        name                          = "pep-vault-kv-ldo-uks-tst-001-spoke"
        custom_network_interface_name = "nic-pep-vault-kv-ldo-uks-tst-001-spoke"
        dns_zone_group_mode           = "none"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
          subresource_names              = ["vault"]
        }
      }
    }
  }

  assert {
    condition     = length(azurerm_private_endpoint.this) == 2
    error_message = "Two endpoints to the same target with distinct names should plan."
  }
}

run "rejects_an_explicit_name_over_64_characters" {
  command = plan

  variables {
    private_endpoints = {
      kv = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        name                = "pep-vault-kv-ldo-uks-tst-001-0123456789-0123456789-0123456789-0123"
        dns_zone_group_mode = "none"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
          subresource_names              = ["vault"]
        }
      }
    }
  }

  expect_failures = [azurerm_private_endpoint.this]
}

run "joins_existing_and_created_application_security_groups" {
  command = plan

  variables {
    private_endpoints = {
      kv = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        dns_zone_group_mode = "none"
        create_asg          = true
        application_security_group_ids = [
          "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/applicationSecurityGroups/asg-ldo-uks-tst-app",
          "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/applicationSecurityGroups/asg-ldo-uks-tst-data",
        ]
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
          subresource_names              = ["vault"]
        }
      }
      st = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        dns_zone_group_mode = "policy"
        application_security_group_ids = [
          "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/applicationSecurityGroups/asg-ldo-uks-tst-data",
        ]
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/stldoukstst001"
          subresource_names              = ["blob"]
        }
      }
    }
  }

  assert {
    condition     = keys(azurerm_private_endpoint_application_security_group_association.this) == ["kv"]
    error_message = "create_asg should keep its association at this[<endpoint key>]."
  }

  assert {
    condition     = keys(azurerm_private_endpoint_application_security_group_association.existing) == ["kv|0", "kv|1", "st|0"]
    error_message = "Existing ASG associations should be keyed <endpoint key>|<list position>, for both endpoint resources."
  }

  assert {
    condition     = azurerm_private_endpoint_application_security_group_association.existing["kv|1"].application_security_group_id == "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/applicationSecurityGroups/asg-ldo-uks-tst-data"
    error_message = "Each association should join the ASG at its list position."
  }
}

run "rejects_an_application_security_group_id_that_is_not_one" {
  command = plan

  variables {
    private_endpoints = {
      kv = {
        subnet_id                      = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        dns_zone_group_mode            = "none"
        application_security_group_ids = ["/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/networkSecurityGroups/nsg-ldo"]
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
          subresource_names              = ["vault"]
        }
      }
    }
  }

  expect_failures = [var.private_endpoints]
}

run "per_endpoint_location_and_tags" {
  command = plan

  variables {
    private_endpoints = {
      west = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet-ukw/subnets/snet-pe"
        location            = "ukwest"
        tags                = { Owner = "data", Tier = "gold" }
        create_asg          = true
        dns_zone_group_mode = "none"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
          subresource_names              = ["vault"]
        }
      }
      south = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        dns_zone_group_mode = "none"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/stldoukstst001"
          subresource_names              = ["blob"]
        }
      }
    }
  }

  assert {
    condition     = azurerm_private_endpoint.this["west"].location == "ukwest" && azurerm_application_security_group.this["west"].location == "ukwest"
    error_message = "An endpoint's location should override the module's, for the endpoint and its ASG."
  }

  assert {
    condition     = azurerm_private_endpoint.this["west"].tags == tomap({ Environment = "tst", Owner = "data", Tier = "gold" })
    error_message = "An endpoint's tags should be merged over the module's tags."
  }

  assert {
    condition     = azurerm_private_endpoint.this["south"].location == "uksouth" && azurerm_private_endpoint.this["south"].tags == tomap({ Environment = "tst", Owner = "platform" })
    error_message = "An endpoint without overrides should take the module's location and tags."
  }
}

run "static_ip_configurations" {
  command = plan

  variables {
    private_endpoints = {
      cosmos = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        dns_zone_group_mode = "none"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.DocumentDB/databaseAccounts/cosmos-ldo-uks-tst-001"
          subresource_names              = ["Sql"]
        }
        ip_configurations = [
          { name = "global", private_ip_address = "10.1.1.10", subresource_name = "Sql", member_name = "cosmos-ldo-uks-tst-001" },
          { name = "uksouth", private_ip_address = "10.1.1.11", subresource_name = "Sql", member_name = "cosmos-ldo-uks-tst-001-uksouth" },
        ]
      }
    }
  }

  assert {
    condition     = length(azurerm_private_endpoint.this["cosmos"].ip_configuration) == 2
    error_message = "Each ip_configurations entry should become an ip_configuration block."
  }

  assert {
    condition     = azurerm_private_endpoint.this["cosmos"].ip_configuration[1].private_ip_address == "10.1.1.11" && azurerm_private_endpoint.this["cosmos"].ip_configuration[1].member_name == "cosmos-ldo-uks-tst-001-uksouth"
    error_message = "Static IP configurations should keep their address and member name."
  }
}

run "manual_connection_sends_its_request_message" {
  command = plan

  variables {
    private_endpoints = {
      partner = {
        subnet_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg-partner/providers/Microsoft.KeyVault/vaults/kv-partner"
          subresource_names              = ["vault"]
          is_manual_connection           = true
          request_message                = "Please approve: platform team private endpoint for the ldo tst workload, change ref CHG-0001."
        }
      }
    }
  }

  assert {
    condition     = azurerm_private_endpoint.this["partner"].private_service_connection[0].request_message == "Please approve: platform team private endpoint for the ldo tst workload, change ref CHG-0001."
    error_message = "A manual connection should send its request message."
  }
}

run "rejects_a_request_message_over_140_characters" {
  command = plan

  variables {
    private_endpoints = {
      partner = {
        subnet_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg-partner/providers/Microsoft.KeyVault/vaults/kv-partner"
          subresource_names              = ["vault"]
          is_manual_connection           = true
          request_message                = "01234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789X"
        }
      }
    }
  }

  expect_failures = [var.private_endpoints]
}

run "rejects_a_request_message_on_an_automatic_connection" {
  command = plan

  variables {
    private_endpoints = {
      kv = {
        subnet_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
          subresource_names              = ["vault"]
          request_message                = "Not sent: automatic connections are approved by RBAC."
        }
        private_dns_zone_group = {
          private_dns_zone_ids = ["/subscriptions/0000/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"]
        }
      }
    }
  }

  expect_failures = [var.private_endpoints]
}
