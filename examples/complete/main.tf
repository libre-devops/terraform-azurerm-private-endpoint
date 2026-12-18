locals {
  location    = lookup(var.regions, var.loc, "uksouth")
  rg_name     = "rg-${var.short}-${var.loc}-${terraform.workspace}-002"
  dns_rg_name = "rg-${var.short}-${var.loc}-${terraform.workspace}-dns-002"
  vnet_name   = "vnet-${var.short}-${var.loc}-${terraform.workspace}-002"
  sa_name     = "st${var.short}${var.loc}${terraform.workspace}002"
  subnet_name = "snet-pe-${local.vnet_name}"
  asg_name    = "asg-${var.short}-${var.loc}-${terraform.workspace}-app-002"
}

module "tags" {
  source  = "libre-devops/tags/azurerm"
  version = "~> 4.0"

  environment     = "prd"
  cost_centre     = "1888/67"
  owner           = "platform@example.com"
  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo
  additional_tags = { Application = "terraform-azurerm-private-endpoint" }
}

module "rg" {
  source  = "libre-devops/rg/azurerm"
  version = "~> 5.0"

  resource_groups = [
    { name = local.rg_name, location = local.location, tags = module.tags.tags },
    { name = local.dns_rg_name, location = local.location, tags = module.tags.tags },
  ]
}

module "network" {
  source  = "libre-devops/network/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  vnet_name     = local.vnet_name
  address_space = ["10.1.0.0/16"]
  subnets = {
    (local.subnet_name) = {
      address_prefixes                  = ["10.1.1.0/24"]
      private_endpoint_network_policies = "Disabled"
    }
  }
}

module "storage" {
  source  = "libre-devops/storage-account/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  storage_accounts = { (local.sa_name) = { public_network_access_enabled = false } }
}

# Stands in for a hub's private DNS zones. In a landing zone they already exist in the hub's resource
# group, and the module only needs that resource group's id.
resource "azurerm_private_dns_zone" "blob" {
  name                = "privatelink.blob.core.windows.net"
  resource_group_name = module.rg.names[local.dns_rg_name]
  tags                = module.tags.tags
}

# An existing application security group the endpoint joins (application_security_group_ids).
resource "azurerm_application_security_group" "app" {
  name                = local.asg_name
  location            = local.location
  resource_group_name = module.rg.names[local.rg_name]
  tags                = module.tags.tags
}

# Complete call: the endpoint's DNS zone group is looked up from the zone table (storage account blob ->
# privatelink.blob.core.windows.net) and the zone id built from the DNS resource group's id. It also
# creates an application security group for the endpoint, joins the existing one, and adds a tag.
module "private_endpoint" {
  source = "../../"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  # The resource group that holds the private DNS zones (typically the hub's).
  private_dns_zone_resource_group_id = module.rg.ids[local.dns_rg_name]

  private_endpoints = {
    "blob" = {
      subnet_id                      = module.network.subnet_ids[local.subnet_name]
      auto_dns_zone_group            = true
      create_asg                     = true
      application_security_group_ids = [azurerm_application_security_group.app.id]
      tags                           = { DataClassification = "internal" }
      private_service_connection = {
        private_connection_resource_id = module.storage.ids[local.sa_name]
        subresource_names              = ["blob"]
      }
    }
  }

  # The module refers to the zone by name, not by the resource, so this example (which creates the zone
  # in the same apply) has to order it. Against an existing hub this is not needed.
  depends_on = [azurerm_private_dns_zone.blob]
}
