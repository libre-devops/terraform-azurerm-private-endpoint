# Private endpoints keyed by a logical name. Names default to pep-<subresource>-<target resource> (the
# target resource name is parsed from the connection id) and the NIC to nic-pep-..., trimmed to the
# Azure limits only when longer. The private DNS zone group is given explicitly, or looked up from the
# zone table (target type and subresource to zone names) through the hub resource group or a zone name
# map, or from the subresource-keyed private_dns_zone_ids map. Endpoints whose zone group Azure Policy
# adds are created by a second resource that ignores the zone group. Optionally create an application
# security group per endpoint and join existing ones. The resource group is passed by id and parsed.

# Endpoints whose zone group the module manages (dns_zone_group_mode module), or that have none (none).
resource "azurerm_private_endpoint" "this" {
  for_each = { for k, pe in local.resolved : k => pe if pe.dns_zone_group_mode != "policy" }

  resource_group_name = local.resource_group_name
  location            = each.value._location
  tags                = each.value._tags

  name                          = each.value.name
  subnet_id                     = each.value.subnet_id
  custom_network_interface_name = each.value.nic_name

  private_service_connection {
    name                              = coalesce(each.value.private_service_connection.name, "pvsc-${each.value.name}")
    is_manual_connection              = each.value.private_service_connection.is_manual_connection
    private_connection_resource_id    = each.value.private_service_connection.private_connection_resource_id
    private_connection_resource_alias = each.value.private_service_connection.private_connection_resource_alias
    # A PLS target sends no groupIds; null keeps the payload clean rather than an empty list.
    subresource_names = each.value.private_service_connection.is_private_link_service ? null : each.value.private_service_connection.subresource_names
    request_message   = each.value.private_service_connection.is_manual_connection ? each.value.private_service_connection.request_message : null
  }

  dynamic "private_dns_zone_group" {
    for_each = local.dns_zone_ids[each.key] != null ? [1] : []

    content {
      name                 = each.value.dns_zone_name
      private_dns_zone_ids = local.dns_zone_ids[each.key]
    }
  }

  dynamic "ip_configuration" {
    for_each = each.value.ip_configurations

    content {
      name               = ip_configuration.value.name
      private_ip_address = ip_configuration.value.private_ip_address
      subresource_name   = ip_configuration.value.subresource_name
      member_name        = ip_configuration.value.member_name
    }
  }

  lifecycle {
    precondition {
      condition     = can(regex("^[A-Za-z0-9]([A-Za-z0-9_.-]{0,62}[A-Za-z0-9_])$", each.value.name))
      error_message = "Private endpoint \"${each.key}\": name \"${each.value.name}\" must be 2 to 64 characters of letters, digits, underscores, periods and hyphens, start with a letter or digit, and end with a letter, digit or underscore."
    }

    precondition {
      condition     = can(regex("^[A-Za-z0-9]([A-Za-z0-9_.-]{0,78}[A-Za-z0-9_])?$", each.value.nic_name))
      error_message = "Private endpoint \"${each.key}\": network interface name \"${each.value.nic_name}\" must be 1 to 80 characters of letters, digits, underscores, periods and hyphens, start with a letter or digit, and end with a letter, digit or underscore."
    }

    precondition {
      condition     = length([for k, pe in local.resolved : k if lower(pe.name) == lower(each.value.name)]) == 1
      error_message = "Private endpoint name \"${each.value.name}\" is used by more than one endpoint (${join(", ", [for k, pe in local.resolved : k if lower(pe.name) == lower(each.value.name)])}). Set name and custom_network_interface_name on all but one of them."
    }

    precondition {
      condition     = length([for k, pe in local.resolved : k if lower(pe.nic_name) == lower(each.value.nic_name)]) == 1
      error_message = "Network interface name \"${each.value.nic_name}\" is used by more than one endpoint (${join(", ", [for k, pe in local.resolved : k if lower(pe.nic_name) == lower(each.value.nic_name)])}). Set custom_network_interface_name on all but one of them."
    }
  }
}

# Endpoints whose private DNS zone group Azure Policy adds after creation (dns_zone_group_mode policy).
# The zone group is ignored so the next plan does not remove it. Lifecycle settings cannot be dynamic,
# which is why this is a second resource and not a switch on the first.
resource "azurerm_private_endpoint" "policy_dns" {
  for_each = { for k, pe in local.resolved : k => pe if pe.dns_zone_group_mode == "policy" }

  resource_group_name = local.resource_group_name
  location            = each.value._location
  tags                = each.value._tags

  name                          = each.value.name
  subnet_id                     = each.value.subnet_id
  custom_network_interface_name = each.value.nic_name

  private_service_connection {
    name                              = coalesce(each.value.private_service_connection.name, "pvsc-${each.value.name}")
    is_manual_connection              = each.value.private_service_connection.is_manual_connection
    private_connection_resource_id    = each.value.private_service_connection.private_connection_resource_id
    private_connection_resource_alias = each.value.private_service_connection.private_connection_resource_alias
    subresource_names                 = each.value.private_service_connection.is_private_link_service ? null : each.value.private_service_connection.subresource_names
    request_message                   = each.value.private_service_connection.is_manual_connection ? each.value.private_service_connection.request_message : null
  }

  dynamic "ip_configuration" {
    for_each = each.value.ip_configurations

    content {
      name               = ip_configuration.value.name
      private_ip_address = ip_configuration.value.private_ip_address
      subresource_name   = ip_configuration.value.subresource_name
      member_name        = ip_configuration.value.member_name
    }
  }

  lifecycle {
    ignore_changes = [private_dns_zone_group]

    precondition {
      condition     = can(regex("^[A-Za-z0-9]([A-Za-z0-9_.-]{0,62}[A-Za-z0-9_])$", each.value.name))
      error_message = "Private endpoint \"${each.key}\": name \"${each.value.name}\" must be 2 to 64 characters of letters, digits, underscores, periods and hyphens, start with a letter or digit, and end with a letter, digit or underscore."
    }

    precondition {
      condition     = can(regex("^[A-Za-z0-9]([A-Za-z0-9_.-]{0,78}[A-Za-z0-9_])?$", each.value.nic_name))
      error_message = "Private endpoint \"${each.key}\": network interface name \"${each.value.nic_name}\" must be 1 to 80 characters of letters, digits, underscores, periods and hyphens, start with a letter or digit, and end with a letter, digit or underscore."
    }

    precondition {
      condition     = length([for k, pe in local.resolved : k if lower(pe.name) == lower(each.value.name)]) == 1
      error_message = "Private endpoint name \"${each.value.name}\" is used by more than one endpoint (${join(", ", [for k, pe in local.resolved : k if lower(pe.name) == lower(each.value.name)])}). Set name and custom_network_interface_name on all but one of them."
    }

    precondition {
      condition     = length([for k, pe in local.resolved : k if lower(pe.nic_name) == lower(each.value.nic_name)]) == 1
      error_message = "Network interface name \"${each.value.nic_name}\" is used by more than one endpoint (${join(", ", [for k, pe in local.resolved : k if lower(pe.nic_name) == lower(each.value.nic_name)])}). Set custom_network_interface_name on all but one of them."
    }
  }
}

resource "azurerm_application_security_group" "this" {
  for_each = { for k, pe in local.resolved : k => pe if pe.create_asg }

  resource_group_name = local.resource_group_name
  location            = each.value._location
  tags                = each.value._tags

  name = coalesce(each.value.asg_name, "asg-${each.value.name}")
}

# Joins each endpoint to the application security group the module created for it (create_asg).
resource "azurerm_private_endpoint_application_security_group_association" "this" {
  for_each = { for k, pe in local.resolved : k => pe if pe.create_asg }

  private_endpoint_id           = local.endpoints[each.key].id
  application_security_group_id = azurerm_application_security_group.this[each.key].id
}

# Joins endpoints to existing application security groups (application_security_group_ids), keyed
# "<endpoint key>|<list position>".
resource "azurerm_private_endpoint_application_security_group_association" "existing" {
  for_each = local.existing_asg_associations

  private_endpoint_id           = local.endpoints[each.value.endpoint].id
  application_security_group_id = each.value.asg_id
}
