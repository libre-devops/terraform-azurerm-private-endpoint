variable "location" {
  description = "Azure region for the private endpoints (and any application security groups the module creates). An endpoint's own location overrides it. A private endpoint must be in the same region as its subnet's virtual network; the module cannot read the subnet's region without a data source, so it does not check this."
  type        = string
}

variable "private_dns_zone_ids" {
  description = "Map of subresource name (for example vault, blob, file, sqlServer) to the private DNS zone id to use for it. Used for endpoints with auto_dns_zone_group = true when the zone table resolves nothing for them (no private_dns_zone_resource_group_id or private_dns_zone_ids_by_name entry, an alias connection, or a target type the table does not know). One zone per subresource: for targets that need several zones or share a subresource name, use private_dns_zone_resource_group_id or private_dns_zone_ids_by_name instead."
  type        = map(string)
  default     = {}
}

variable "private_dns_zone_ids_by_name" {
  description = "Map of private DNS zone name (for example privatelink.vaultcore.azure.net) to its zone id, used by the zone table lookup for endpoints with auto_dns_zone_group = true. An entry here wins over the id built from private_dns_zone_resource_group_id. The private-dns-zone module's private_dns_zone_ids output has this shape."
  type        = map(string)
  default     = {}

  validation {
    condition = alltrue([
      for name, id in var.private_dns_zone_ids_by_name :
      lower(try(provider::azurerm::parse_resource_id(id).full_resource_type, "")) == "microsoft.network/privatednszones" && lower(try(provider::azurerm::parse_resource_id(id).resource_name, "")) == lower(name)
    ])
    error_message = "Each private_dns_zone_ids_by_name value must be a private DNS zone id (.../providers/Microsoft.Network/privateDnsZones/<name>) whose zone name matches its key."
  }
}

variable "private_dns_zone_region_codes" {
  description = "Map of region name (for example uksouth) to the Azure Backup geo code (for example uks) used to fill {regionCode} in zone table entries. Merged over the module's built-in list, so set it only for a region the module does not know yet or to correct one."
  type        = map(string)
  default     = {}
}

variable "private_dns_zone_resource_group_id" {
  description = "Resource id of the resource group that holds your private DNS zones (typically the hub's). Endpoints with auto_dns_zone_group = true get the zone ids the zone table lists for their target type and subresource, built by name as <this id>/providers/Microsoft.Network/privateDnsZones/<zone>. Every zone the table lists for an endpoint must exist there, or the apply fails; use private_dns_zone_ids_by_name to map zones that live elsewhere."
  type        = string
  default     = null

  validation {
    condition     = var.private_dns_zone_resource_group_id == null || try(provider::azurerm::parse_resource_id(var.private_dns_zone_resource_group_id).resource_type, "") == "resourceGroups"
    error_message = "private_dns_zone_resource_group_id must be a resource group id of the form /subscriptions/<sub>/resourceGroups/<name>."
  }
}

variable "private_dns_zone_table_overrides" {
  description = "Extra or replacement zone table entries: map of target resource type (for example Microsoft.Cache/redisEnterprise) to a map of subresource to the list of private DNS zone names an endpoint needs. Merged over the built-in table per type and subresource (case-insensitive), so an entry here replaces the built-in zones for that subresource only. Zone names may use {regionName}, {region} and {regionCode}. Use it for targets the table leaves out, new services, or Azure Government and 21Vianet zone names."
  type        = map(map(list(string)))
  default     = {}

  validation {
    condition     = alltrue([for t in keys(var.private_dns_zone_table_overrides) : can(regex("^[A-Za-z0-9.]+/[A-Za-z0-9/]+$", t))])
    error_message = "private_dns_zone_table_overrides keys must be resource types of the form Microsoft.<Provider>/<type>."
  }
}

variable "private_endpoints" {
  description = <<-EOT
    Private endpoints to create, keyed by a logical name.

    name defaults to pep-<subresource>-<target resource> (the target resource name is parsed from the
    connection id; the map key for alias connections), trimmed to 64 characters when longer, and
    custom_network_interface_name to nic-pep-<...>, trimmed to 80. Names that already fit are not
    changed. Two endpoints in one call must not resolve to the same name or NIC name (for example two
    endpoints to the same target and subresource from different vnets): set name and
    custom_network_interface_name on one of them.

    location and tags: an endpoint's own location overrides the module's, and its tags are merged over
    the module's tags. target_location is the target resource's region, used only to fill region
    specific zone names; it defaults to the endpoint's location (set it for a cross-region endpoint, or
    to the paired region for an AzureBackup_secondary endpoint).

    DNS, set by dns_zone_group_mode:
    - module (default): the module manages the private DNS zone group. Precedence: private_dns_zone_group
      (explicit zone ids), then, with auto_dns_zone_group = true, the zone table (target type and
      subresource to zone names, resolved through private_dns_zone_ids_by_name and
      private_dns_zone_resource_group_id), then the subresource-keyed private_dns_zone_ids map, else none.
      Alias connections carry no resource type, so the table cannot serve them.
    - policy: Azure Policy (for example the Azure Landing Zones DeployIfNotExists assignments) adds the
      zone group after creation. The endpoint is created by a second resource that ignores changes to
      the zone group, so the next plan does not remove it. Moving an existing endpoint between module and
      policy needs a moved block in the calling configuration.
    - none: no zone group (DNS is handled elsewhere, for example custom DNS or conditional forwarders).

    ASGs: create_asg = true creates an application security group for the endpoint and joins it;
    application_security_group_ids joins existing ones. Those associations are keyed by list position,
    so add new ids at the end rather than reordering.

    request_message is sent only with a manual connection (is_manual_connection = true), at most 140
    characters.
  EOT
  type = map(object({
    subnet_id                      = string
    name                           = optional(string)
    custom_network_interface_name  = optional(string)
    location                       = optional(string)
    target_location                = optional(string)
    tags                           = optional(map(string), {})
    dns_zone_group_mode            = optional(string, "module")
    auto_dns_zone_group            = optional(bool, false)
    create_asg                     = optional(bool, false)
    asg_name                       = optional(string)
    application_security_group_ids = optional(list(string), [])

    private_service_connection = object({
      name                              = optional(string)
      is_manual_connection              = optional(bool, false)
      private_connection_resource_id    = optional(string)
      private_connection_resource_alias = optional(string)
      subresource_names                 = optional(list(string))
      # A private link service target takes NO subresource names (it is the one target kind
      # without groupIds); set this instead of subresource_names to state the intent.
      is_private_link_service = optional(bool, false)
      request_message         = optional(string)
    })

    private_dns_zone_group = optional(object({
      name                 = optional(string, "default")
      private_dns_zone_ids = list(string)
    }))

    ip_configurations = optional(list(object({
      name               = string
      private_ip_address = string
      subresource_name   = optional(string)
      member_name        = optional(string)
    })), [])
  }))
  default = {}

  validation {
    condition = alltrue([
      for pe in values(var.private_endpoints) :
      (pe.private_service_connection.private_connection_resource_id != null) != (pe.private_service_connection.private_connection_resource_alias != null)
    ])
    error_message = "Each private_service_connection must set exactly one of private_connection_resource_id or private_connection_resource_alias."
  }

  validation {
    condition = alltrue([
      for pe in values(var.private_endpoints) :
      pe.private_service_connection.is_manual_connection || pe.private_service_connection.is_private_link_service ? true : (pe.private_service_connection.subresource_names != null && length(coalesce(pe.private_service_connection.subresource_names, [])) > 0)
    ])
    error_message = "A non-manual private_service_connection must set subresource_names (for example [\"vault\"] or [\"blob\"]), or declare is_private_link_service = true for a PLS target, which takes none."
  }

  validation {
    condition = alltrue([
      for pe in values(var.private_endpoints) :
      !pe.private_service_connection.is_private_link_service || length(coalesce(pe.private_service_connection.subresource_names, [])) == 0
    ])
    error_message = "A private link service connection must not set subresource_names; a PLS has no groupIds."
  }

  validation {
    condition = alltrue([
      for pe in values(var.private_endpoints) : contains(["module", "policy", "none"], pe.dns_zone_group_mode)
    ])
    error_message = "dns_zone_group_mode must be module, policy or none."
  }

  validation {
    condition = alltrue([
      for pe in values(var.private_endpoints) :
      pe.dns_zone_group_mode == "module" || (pe.private_dns_zone_group == null && !pe.auto_dns_zone_group)
    ])
    error_message = "private_dns_zone_group and auto_dns_zone_group apply only with dns_zone_group_mode = \"module\". With policy, Azure Policy adds the zone group; with none, DNS is handled outside the endpoint."
  }

  validation {
    condition = alltrue([
      for pe in values(var.private_endpoints) :
      pe.private_service_connection.request_message == null || pe.private_service_connection.is_manual_connection
    ])
    error_message = "request_message is sent only with a manual connection; set is_manual_connection = true or remove request_message."
  }

  validation {
    condition = alltrue([
      for pe in values(var.private_endpoints) :
      pe.private_service_connection.request_message == null ? true : (length(pe.private_service_connection.request_message) >= 1 && length(pe.private_service_connection.request_message) <= 140)
    ])
    error_message = "request_message must be 1 to 140 characters (the azurerm provider's limit; some services accept less)."
  }

  validation {
    condition = alltrue(flatten([
      for pe in values(var.private_endpoints) : [
        for id in pe.application_security_group_ids :
        lower(try(provider::azurerm::parse_resource_id(id).full_resource_type, "")) == "microsoft.network/applicationsecuritygroups"
      ]
    ]))
    error_message = "Each application_security_group_ids entry must be an application security group id (.../providers/Microsoft.Network/applicationSecurityGroups/<name>)."
  }

  validation {
    condition = alltrue([
      for pe in values(var.private_endpoints) :
      length(distinct(pe.application_security_group_ids)) == length(pe.application_security_group_ids)
    ])
    error_message = "An endpoint's application_security_group_ids must not repeat an id."
  }
}

variable "resource_group_id" {
  description = "Resource id of the resource group to create the private endpoints in. The name and subscription are parsed from it (pass the rg module's ids output)."
  type        = string

  validation {
    condition     = try(provider::azurerm::parse_resource_id(var.resource_group_id).resource_type, "") == "resourceGroups"
    error_message = "resource_group_id must be a resource group id of the form /subscriptions/<sub>/resourceGroups/<name>."
  }
}

variable "tags" {
  description = "Tags to apply to the private endpoints and the application security groups the module creates. An endpoint's own tags are merged over these."
  type        = map(string)
  default     = {}
}
