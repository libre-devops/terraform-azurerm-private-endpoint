# Plan-time tests for the private DNS zone group: the zone table lookup, region placeholders, the
# precedence between DNS sources, and the policy and none DNS modes. The azurerm provider is mocked.
#   terraform init -backend=false && terraform test

mock_provider "azurerm" {}

variables {
  resource_group_id                  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001"
  location                           = "uksouth"
  private_dns_zone_resource_group_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourcegroups/rg-ldo-uks-hub-dns"
  private_endpoints                  = {}
}

run "ai_services_get_three_zones_from_the_hub" {
  command = plan

  variables {
    private_endpoints = {
      ai = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.CognitiveServices/accounts/ais-ldo-uks-tst-001"
          subresource_names              = ["account"]
        }
      }
    }
  }

  assert {
    condition = azurerm_private_endpoint.this["ai"].private_dns_zone_group[0].private_dns_zone_ids == tolist([
      "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-ldo-uks-hub-dns/providers/Microsoft.Network/privateDnsZones/privatelink.cognitiveservices.azure.com",
      "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-ldo-uks-hub-dns/providers/Microsoft.Network/privateDnsZones/privatelink.openai.azure.com",
      "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-ldo-uks-hub-dns/providers/Microsoft.Network/privateDnsZones/privatelink.services.ai.azure.com",
    ])
    error_message = "A Foundry Tools (AI Services) account endpoint should get the three zones, built from the hub resource group id with canonical casing."
  }

  assert {
    condition     = output.private_dns_zone_names["ai"] == tolist(["privatelink.cognitiveservices.azure.com", "privatelink.openai.azure.com", "privatelink.services.ai.azure.com"])
    error_message = "private_dns_zone_names should list the table's zones for the endpoint."
  }
}

run "azure_monitor_gets_five_zones_from_the_name_map" {
  command = plan

  variables {
    private_dns_zone_resource_group_id = null
    private_dns_zone_ids_by_name = {
      "privatelink.monitor.azure.com"             = "/subscriptions/2222/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.monitor.azure.com"
      "privatelink.oms.opinsights.azure.com"      = "/subscriptions/2222/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.oms.opinsights.azure.com"
      "privatelink.ods.opinsights.azure.com"      = "/subscriptions/2222/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.ods.opinsights.azure.com"
      "privatelink.agentsvc.azure-automation.net" = "/subscriptions/2222/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.agentsvc.azure-automation.net"
      "privatelink.blob.core.windows.net"         = "/subscriptions/2222/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net"
    }
    private_endpoints = {
      ampls = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/microsoft.insights/privateLinkScopes/ampls-ldo-uks-tst-001"
          subresource_names              = ["azuremonitor"]
        }
      }
    }
  }

  assert {
    condition = azurerm_private_endpoint.this["ampls"].private_dns_zone_group[0].private_dns_zone_ids == tolist([
      "/subscriptions/2222/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.monitor.azure.com",
      "/subscriptions/2222/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.oms.opinsights.azure.com",
      "/subscriptions/2222/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.ods.opinsights.azure.com",
      "/subscriptions/2222/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.agentsvc.azure-automation.net",
      "/subscriptions/2222/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net",
    ])
    error_message = "An Azure Monitor private link scope endpoint should get its five zones from the zone name map (type matched case-insensitively)."
  }
}

run "aml_workspace_gets_two_zones" {
  command = plan

  variables {
    private_endpoints = {
      mlw = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.MachineLearningServices/workspaces/mlw-ldo-uks-tst-001"
          subresource_names              = ["amlworkspace"]
        }
      }
    }
  }

  assert {
    condition = azurerm_private_endpoint.this["mlw"].private_dns_zone_group[0].private_dns_zone_ids == tolist([
      "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-ldo-uks-hub-dns/providers/Microsoft.Network/privateDnsZones/privatelink.api.azureml.ms",
      "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-ldo-uks-hub-dns/providers/Microsoft.Network/privateDnsZones/privatelink.notebooks.azure.net",
    ])
    error_message = "An Azure Machine Learning workspace endpoint should get the api and notebooks zones."
  }
}

run "sql_subresource_depends_on_the_target_type" {
  command = plan

  variables {
    private_endpoints = {
      cosmos = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.DocumentDB/databaseAccounts/cosmos-ldo-uks-tst-001"
          subresource_names              = ["Sql"]
        }
      }
      synapse = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Synapse/workspaces/synw-ldo-uks-tst-001"
          subresource_names              = ["Sql"]
        }
      }
    }
  }

  assert {
    condition     = azurerm_private_endpoint.this["cosmos"].private_dns_zone_group[0].private_dns_zone_ids == tolist(["/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-ldo-uks-hub-dns/providers/Microsoft.Network/privateDnsZones/privatelink.documents.azure.com"])
    error_message = "Cosmos DB Sql should use privatelink.documents.azure.com."
  }

  assert {
    condition     = azurerm_private_endpoint.this["synapse"].private_dns_zone_group[0].private_dns_zone_ids == tolist(["/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-ldo-uks-hub-dns/providers/Microsoft.Network/privateDnsZones/privatelink.sql.azuresynapse.net"])
    error_message = "Synapse Sql should use privatelink.sql.azuresynapse.net."
  }
}

run "region_placeholders_are_filled" {
  command = plan

  variables {
    private_endpoints = {
      aks = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.ContainerService/managedClusters/aks-ldo-uks-tst-001"
          subresource_names              = ["management"]
        }
      }
      # Cross-region: the target lives in UK West, so its zone does too.
      backup = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        target_location     = "UK West"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.RecoveryServices/vaults/rsv-ldo-ukw-tst-001"
          subresource_names              = ["AzureBackup"]
        }
      }
      prometheus = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Monitor/accounts/amw-ldo-uks-tst-001"
          subresource_names              = ["prometheusMetrics"]
        }
      }
    }
  }

  assert {
    condition     = output.private_dns_zone_names["aks"] == tolist(["privatelink.uksouth.azmk8s.io"])
    error_message = "{regionName} should be filled from the endpoint's location."
  }

  assert {
    condition     = output.private_dns_zone_names["backup"] == tolist(["privatelink.ukw.backup.windowsazure.com", "privatelink.blob.core.windows.net", "privatelink.queue.core.windows.net"])
    error_message = "{regionCode} should be filled with the geo code of target_location (UK West is ukw)."
  }

  assert {
    condition     = output.private_dns_zone_names["prometheus"] == tolist(["privatelink.uksouth.prometheus.monitor.azure.com"])
    error_message = "{region} should be filled from the endpoint's location."
  }

  assert {
    condition     = length(azurerm_private_endpoint.this["backup"].private_dns_zone_group[0].private_dns_zone_ids) == 3
    error_message = "The backup endpoint should get all three zones."
  }
}

run "unknown_region_code_warns_and_attaches_the_rest" {
  command = plan

  variables {
    private_endpoints = {
      backup = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        target_location     = "futureregion"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.RecoveryServices/vaults/rsv-ldo-tst-001"
          subresource_names              = ["AzureBackup"]
        }
      }
    }
  }

  assert {
    condition     = length(azurerm_private_endpoint.this["backup"].private_dns_zone_group[0].private_dns_zone_ids) == 2
    error_message = "Without a region code only the blob and queue zones can be attached."
  }

  expect_failures = [check.endpoints_have_all_table_zones]
}

run "region_codes_input_fills_an_unknown_region" {
  command = plan

  variables {
    private_dns_zone_region_codes = { "Future Region" = "FRG" }
    private_endpoints = {
      backup = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        target_location     = "futureregion"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.RecoveryServices/vaults/rsv-ldo-tst-001"
          subresource_names              = ["AzureBackup"]
        }
      }
    }
  }

  assert {
    condition     = output.private_dns_zone_names["backup"][0] == "privatelink.frg.backup.windowsazure.com"
    error_message = "private_dns_zone_region_codes should supply the code for a region the built-in list lacks."
  }
}

run "zone_name_map_wins_over_the_hub_resource_group" {
  command = plan

  variables {
    private_dns_zone_ids_by_name = {
      "privatelink.openai.azure.com" = "/subscriptions/3333/resourceGroups/rg-dns-ai/providers/Microsoft.Network/privateDnsZones/privatelink.openai.azure.com"
    }
    private_endpoints = {
      ai = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.CognitiveServices/accounts/ais-ldo-uks-tst-001"
          subresource_names              = ["account"]
        }
      }
    }
  }

  assert {
    condition = azurerm_private_endpoint.this["ai"].private_dns_zone_group[0].private_dns_zone_ids == tolist([
      "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-ldo-uks-hub-dns/providers/Microsoft.Network/privateDnsZones/privatelink.cognitiveservices.azure.com",
      "/subscriptions/3333/resourceGroups/rg-dns-ai/providers/Microsoft.Network/privateDnsZones/privatelink.openai.azure.com",
      "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-ldo-uks-hub-dns/providers/Microsoft.Network/privateDnsZones/privatelink.services.ai.azure.com",
    ])
    error_message = "A zone in private_dns_zone_ids_by_name should win over the id built from the hub resource group."
  }
}

run "partial_zone_name_map_warns" {
  command = plan

  variables {
    private_dns_zone_resource_group_id = null
    private_dns_zone_ids_by_name = {
      "privatelink.openai.azure.com" = "/subscriptions/3333/resourceGroups/rg-dns-ai/providers/Microsoft.Network/privateDnsZones/privatelink.openai.azure.com"
    }
    private_endpoints = {
      ai = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.CognitiveServices/accounts/ais-ldo-uks-tst-001"
          subresource_names              = ["account"]
        }
      }
    }
  }

  assert {
    condition     = azurerm_private_endpoint.this["ai"].private_dns_zone_group[0].private_dns_zone_ids == tolist(["/subscriptions/3333/resourceGroups/rg-dns-ai/providers/Microsoft.Network/privateDnsZones/privatelink.openai.azure.com"])
    error_message = "Only the zone the map holds should be attached."
  }

  expect_failures = [check.endpoints_have_all_table_zones]
}

run "explicit_zone_group_wins_over_everything" {
  command = plan

  variables {
    private_dns_zone_ids = {
      vault = "/subscriptions/4444/resourceGroups/rg-legacy/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"
    }
    private_endpoints = {
      kv = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
          subresource_names              = ["vault"]
        }
        private_dns_zone_group = {
          name                 = "kv-dns"
          private_dns_zone_ids = ["/subscriptions/5555/resourceGroups/rg-explicit/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"]
        }
      }
    }
  }

  assert {
    condition     = azurerm_private_endpoint.this["kv"].private_dns_zone_group[0].private_dns_zone_ids == tolist(["/subscriptions/5555/resourceGroups/rg-explicit/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"])
    error_message = "An explicit private_dns_zone_group should win over the zone table and the subresource map."
  }

  assert {
    condition     = azurerm_private_endpoint.this["kv"].private_dns_zone_group[0].name == "kv-dns"
    error_message = "The explicit zone group name should be used."
  }
}

run "zone_table_wins_over_the_subresource_map" {
  command = plan

  variables {
    private_dns_zone_ids = {
      vault = "/subscriptions/4444/resourceGroups/rg-legacy/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"
    }
    private_endpoints = {
      kv = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
          subresource_names              = ["vault"]
        }
      }
    }
  }

  assert {
    condition     = azurerm_private_endpoint.this["kv"].private_dns_zone_group[0].private_dns_zone_ids == tolist(["/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-ldo-uks-hub-dns/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"])
    error_message = "The zone table (through the hub resource group) should win over the subresource-keyed map."
  }
}

run "subresource_map_serves_targets_the_table_does_not_know" {
  command = plan

  variables {
    private_dns_zone_ids = {
      redisEnterprise = "/subscriptions/4444/resourceGroups/rg-legacy/providers/Microsoft.Network/privateDnsZones/privatelink.redis.azure.net"
    }
    private_endpoints = {
      amr = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Cache/redisEnterprise/amr-ldo-uks-tst-001"
          subresource_names              = ["redisEnterprise"]
        }
      }
    }
  }

  assert {
    condition     = azurerm_private_endpoint.this["amr"].private_dns_zone_group[0].private_dns_zone_ids == tolist(["/subscriptions/4444/resourceGroups/rg-legacy/providers/Microsoft.Network/privateDnsZones/privatelink.redis.azure.net"])
    error_message = "A target type the table leaves out should fall through to the subresource map."
  }
}

run "table_overrides_add_a_target" {
  command = plan

  variables {
    private_dns_zone_table_overrides = {
      "Microsoft.Cache/redisEnterprise" = { redisEnterprise = ["privatelink.redis.azure.net"] }
    }
    private_endpoints = {
      amr = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Cache/redisEnterprise/amr-ldo-uks-tst-001"
          subresource_names              = ["redisEnterprise"]
        }
      }
      # Web app deployment slots use the group id sites-<slot>.
      slot = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Web/sites/app-ldo-uks-tst-001"
          subresource_names              = ["sites-staging"]
        }
      }
    }
  }

  assert {
    condition     = azurerm_private_endpoint.this["amr"].private_dns_zone_group[0].private_dns_zone_ids == tolist(["/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-ldo-uks-hub-dns/providers/Microsoft.Network/privateDnsZones/privatelink.redis.azure.net"])
    error_message = "A private_dns_zone_table_overrides entry should be looked up like a built-in one."
  }

  assert {
    condition     = output.private_dns_zone_table["microsoft.cache/redisenterprise"]["redisenterprise"] == tolist(["privatelink.redis.azure.net"])
    error_message = "The private_dns_zone_table output should include the overrides, keyed lower case."
  }

  assert {
    condition     = output.private_dns_zone_names["slot"] == tolist(["privatelink.azurewebsites.net"])
    error_message = "A web app slot (sites-<slot>) should use the sites zone."
  }
}

run "alias_connection_needs_explicit_zones" {
  command = plan

  variables {
    private_endpoints = {
      partner = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_alias = "pls-partner.00000000-0000-0000-0000-000000000000.uksouth.azure.privatelinkservice"
          subresource_names                 = ["vault"]
        }
      }
    }
  }

  assert {
    condition     = length(azurerm_private_endpoint.this["partner"].private_dns_zone_group) == 0 && length(output.private_dns_zone_names["partner"]) == 0
    error_message = "An alias connection has no resource type, so the zone table cannot serve it."
  }

  assert {
    condition     = azurerm_private_endpoint.this["partner"].name == "pep-vault-partner"
    error_message = "An alias connection's name should fall back to the map key."
  }

  expect_failures = [check.endpoints_resolve_dns]
}

run "alias_connection_with_explicit_zones" {
  command = plan

  variables {
    private_endpoints = {
      partner = {
        subnet_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        private_service_connection = {
          private_connection_resource_alias = "pls-partner.00000000-0000-0000-0000-000000000000.uksouth.azure.privatelinkservice"
          subresource_names                 = ["vault"]
        }
        private_dns_zone_group = {
          private_dns_zone_ids = ["/subscriptions/5555/resourceGroups/rg-explicit/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"]
        }
      }
    }
  }

  assert {
    condition     = azurerm_private_endpoint.this["partner"].private_service_connection[0].private_connection_resource_alias == "pls-partner.00000000-0000-0000-0000-000000000000.uksouth.azure.privatelinkservice" && azurerm_private_endpoint.this["partner"].private_service_connection[0].private_connection_resource_id == null
    error_message = "An alias connection should send the alias and no resource id."
  }

  assert {
    condition     = length(azurerm_private_endpoint.this["partner"].private_dns_zone_group) == 1
    error_message = "An alias connection with an explicit zone group should get it."
  }
}

run "policy_mode_uses_the_second_resource_and_does_not_warn" {
  command = plan

  variables {
    private_endpoints = {
      kv = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        dns_zone_group_mode = "policy"
        create_asg          = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
          subresource_names              = ["vault"]
        }
      }
      st = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/stldoukstst001"
          subresource_names              = ["blob"]
        }
      }
    }
  }

  assert {
    condition     = keys(azurerm_private_endpoint.policy_dns) == ["kv"] && keys(azurerm_private_endpoint.this) == ["st"]
    error_message = "A policy-mode endpoint should be created by the policy_dns resource and the others by this."
  }

  assert {
    condition     = length(azurerm_private_endpoint.policy_dns["kv"].private_dns_zone_group) == 0
    error_message = "The module should not set a zone group on a policy-mode endpoint."
  }

  assert {
    condition     = output.names == { kv = "pep-vault-kv-ldo-uks-tst-001", st = "pep-blob-stldoukstst001" }
    error_message = "The outputs should cover endpoints from both resources."
  }

  assert {
    condition     = length(azurerm_private_endpoint_application_security_group_association.this) == 1
    error_message = "A policy-mode endpoint should still join its application security group."
  }
}

run "none_mode_has_no_zone_group_and_does_not_warn" {
  command = plan

  variables {
    private_endpoints = {
      kv = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        dns_zone_group_mode = "none"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
          subresource_names              = ["vault"]
        }
      }
    }
  }

  assert {
    condition     = length(azurerm_private_endpoint.this["kv"].private_dns_zone_group) == 0 && length(azurerm_private_endpoint.policy_dns) == 0
    error_message = "A none-mode endpoint should be created by this, with no zone group."
  }

  assert {
    condition     = output.private_dns_zone_names["kv"] == tolist(["privatelink.vaultcore.azure.net"])
    error_message = "private_dns_zone_names should still list the zones, for DNS managed elsewhere."
  }
}

run "rejects_a_zone_group_with_policy_mode" {
  command = plan

  variables {
    private_endpoints = {
      kv = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        dns_zone_group_mode = "policy"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
          subresource_names              = ["vault"]
        }
      }
    }
  }

  expect_failures = [var.private_endpoints]
}

run "rejects_an_unknown_dns_mode" {
  command = plan

  variables {
    private_endpoints = {
      kv = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        dns_zone_group_mode = "azure"
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
          subresource_names              = ["vault"]
        }
      }
    }
  }

  expect_failures = [var.private_endpoints]
}

run "rejects_a_zone_map_entry_that_is_not_a_zone_id" {
  command = plan

  variables {
    private_dns_zone_ids_by_name = {
      "privatelink.vaultcore.azure.net" = "privatelink.vaultcore.azure.net"
    }
    private_endpoints = {
      kv = {
        subnet_id           = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
        auto_dns_zone_group = true
        private_service_connection = {
          private_connection_resource_id = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-ldo-uks-tst-001"
          subresource_names              = ["vault"]
        }
      }
    }
  }

  expect_failures = [var.private_dns_zone_ids_by_name]
}
