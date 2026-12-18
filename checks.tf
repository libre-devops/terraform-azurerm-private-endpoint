# check blocks run after every plan and apply and emit a warning (without blocking) when an
# invariant is violated. They are the place to enforce module-wide consistency.

# The module does nothing without at least one private endpoint.
check "has_private_endpoints" {
  assert {
    condition     = length(var.private_endpoints) > 0
    error_message = "No private_endpoints were supplied, so this module creates nothing."
  }
}

# A private endpoint without DNS resolution usually cannot be reached by name. Warn when an endpoint in
# module DNS mode has no private DNS zone group, explicit or looked up. Manual connections and private
# link service targets (no privatelink zone: consumers use the endpoint IP) are left out, as are the
# policy and none modes, where DNS is handled outside the module.
check "endpoints_resolve_dns" {
  assert {
    condition = length([
      for k, pe in local.resolved : k
      if pe.dns_zone_group_mode == "module" && !pe.private_service_connection.is_manual_connection && !pe.private_service_connection.is_private_link_service && local.dns_zone_ids[k] == null
    ]) == 0
    error_message = "These private endpoints have no private DNS zone group and none could be looked up: ${join(", ", [for k, pe in local.resolved : k if pe.dns_zone_group_mode == "module" && !pe.private_service_connection.is_manual_connection && !pe.private_service_connection.is_private_link_service && local.dns_zone_ids[k] == null])}. Clients will not resolve them by name. Set private_dns_zone_group; or set auto_dns_zone_group = true with private_dns_zone_resource_group_id, private_dns_zone_ids_by_name or private_dns_zone_ids (alias connections need private_dns_zone_group or private_dns_zone_ids); or set dns_zone_group_mode to policy or none when DNS is handled elsewhere."
  }
}

# The zone table lists every zone a target needs (three for Foundry Tools, five for an Azure Monitor
# private link scope). Warn when the module attached only some of them: a zone missing from
# private_dns_zone_ids_by_name with no private_dns_zone_resource_group_id, or a {regionCode} zone for a
# region with no known code.
check "endpoints_have_all_table_zones" {
  assert {
    condition = length([
      for k, pe in local.resolved : k
      if pe.dns_zone_group_mode == "module" && pe.private_dns_zone_group == null && pe.auto_dns_zone_group && length(pe._table_zone_ids) > 0 && length(pe._table_zones_missing) > 0
    ]) == 0
    error_message = "These private endpoints got only some of the zones the zone table lists for them (missing zones in brackets): ${join("; ", [for k, pe in local.resolved : "${k} [${join(", ", pe._table_zones_missing)}]" if pe.dns_zone_group_mode == "module" && pe.private_dns_zone_group == null && pe.auto_dns_zone_group && length(pe._table_zone_ids) > 0 && length(pe._table_zones_missing) > 0])}. Add the zones to private_dns_zone_ids_by_name, set private_dns_zone_resource_group_id, add a region code to private_dns_zone_region_codes for an unfilled {regioncode}, or set private_dns_zone_group to choose the zones yourself."
  }
}
