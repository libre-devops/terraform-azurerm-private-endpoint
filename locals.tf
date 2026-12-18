locals {
  rg                  = provider::azurerm::parse_resource_id(var.resource_group_id)
  resource_group_name = local.rg.resource_group_name

  # The zone table flattened to "<type>|<subresource>" -> zone names, with the caller's overrides
  # (lower-cased) merged over the built-in entries one subresource at a time.
  private_dns_zone_table_flat = merge(
    merge([for t, subs in local.private_dns_zone_table_builtin : { for s, zones in subs : "${t}|${s}" => tolist(zones) }]...),
    merge(concat([{}], [for t, subs in var.private_dns_zone_table_overrides : { for s, zones in subs : "${lower(t)}|${lower(s)}" => tolist(zones) }])...),
  )

  # The same, nested back to type -> subresource -> zone names, for the private_dns_zone_table output.
  private_dns_zone_table = tomap({
    for t in distinct([for k in keys(local.private_dns_zone_table_flat) : split("|", k)[0]]) : t => tomap({
      for k, zones in local.private_dns_zone_table_flat : split("|", k)[1] => zones if split("|", k)[0] == t
    })
  })

  private_dns_zone_region_codes = merge(
    local.private_dns_zone_region_codes_builtin,
    { for r, c in var.private_dns_zone_region_codes : lower(replace(r, " ", "")) => lower(c) },
  )

  # The zone table resolves ids only when a source is given. Without one its results are known to be
  # empty, so a 5.0.0-style call (subresource map only) never waits on the target's id to plan its
  # zone group.
  private_dns_zone_table_enabled = var.private_dns_zone_resource_group_id != null || length(var.private_dns_zone_ids_by_name) > 0

  # Zone name -> id lookups. Keys are compared lower case; the hub resource group id is rebuilt from
  # its parsed parts so the zone ids carry the canonical resourceGroups casing.
  private_dns_zone_ids_by_name = { for n, id in var.private_dns_zone_ids_by_name : lower(n) => id }
  private_dns_zone_rg_id = (
    var.private_dns_zone_resource_group_id == null ? null :
    "/subscriptions/${provider::azurerm::parse_resource_id(var.private_dns_zone_resource_group_id).subscription_id}/resourceGroups/${provider::azurerm::parse_resource_id(var.private_dns_zone_resource_group_id).resource_group_name}"
  )

  # First pass: what can be read straight from the input and the connection id.
  private_endpoints = {
    for k, pe in var.private_endpoints : k => merge(pe, {
      # First subresource drives naming and the DNS lookups; "svc" when none is given.
      _subresource = try(pe.private_service_connection.subresource_names[0], "svc")
      # Target resource name parsed from the connection id; falls back to the map key for alias connections.
      _target = try(provider::azurerm::parse_resource_id(pe.private_service_connection.private_connection_resource_id).resource_name, k)
      # Target resource type (lower case) for the zone table; null for alias connections.
      _type     = try(lower(provider::azurerm::parse_resource_id(pe.private_service_connection.private_connection_resource_id).full_resource_type), null)
      _location = coalesce(pe.location, var.location)
      _tags     = merge(var.tags, pe.tags)
    })
  }

  # Second pass: names, and the zone names the table lists for the target, with region placeholders filled.
  private_endpoints_named = {
    for k, pe in local.private_endpoints : k => merge(pe, {
      # Default names are trimmed to the Azure limits (private endpoint 64, network interface 80) only when
      # longer, cutting back to the last letter, digit or underscore so the name still ends validly.
      name = pe.name != null ? pe.name : (
        length("pep-${replace(pe._subresource, "_", "-")}-${pe._target}") <= 64 ? "pep-${replace(pe._subresource, "_", "-")}-${pe._target}" :
        regex("^(.*[A-Za-z0-9_])", substr("pep-${replace(pe._subresource, "_", "-")}-${pe._target}", 0, 64))[0]
      )
      nic_name = pe.custom_network_interface_name != null ? pe.custom_network_interface_name : (
        length("nic-pep-${replace(pe._subresource, "_", "-")}-${pe._target}") <= 80 ? "nic-pep-${replace(pe._subresource, "_", "-")}-${pe._target}" :
        regex("^(.*[A-Za-z0-9_])", substr("nic-pep-${replace(pe._subresource, "_", "-")}-${pe._target}", 0, 80))[0]
      )
      dns_zone_name = coalesce(try(pe.private_dns_zone_group.name, null), "default")

      # Zone names from the table. Web app deployment slots use the group id sites-<slot>.
      _table_zone_names = pe._type == null ? tolist([]) : tolist([
        for z in try(local.private_dns_zone_table_flat["${pe._type}|${pe._type == "microsoft.web/sites" && startswith(lower(pe._subresource), "sites-") ? "sites" : lower(pe._subresource)}"], []) :
        replace(replace(replace(lower(z),
          "{regionname}", lower(replace(coalesce(pe.target_location, pe._location), " ", ""))),
          "{region}", lower(replace(coalesce(pe.target_location, pe._location), " ", ""))),
          "{regioncode}", lookup(local.private_dns_zone_region_codes, lower(replace(coalesce(pe.target_location, pe._location), " ", "")), "{regioncode}")
        )
      ])
    })
  }

  # Third pass: resolve the zone ids and pick the DNS source by precedence.
  resolved = {
    for k, pe in local.private_endpoints_named : k => merge(pe, {
      # Table zones resolved to ids: the by-name map wins, then the hub resource group. A zone with an
      # unfilled placeholder (an unknown region code) or no source is left out and reported by a check.
      _table_zone_ids = !local.private_dns_zone_table_enabled ? tolist([]) : tolist([
        for z in pe._table_zone_names :
        contains(keys(local.private_dns_zone_ids_by_name), z) ? local.private_dns_zone_ids_by_name[z] : "${local.private_dns_zone_rg_id}/providers/Microsoft.Network/privateDnsZones/${z}"
        if !strcontains(z, "{") && (contains(keys(local.private_dns_zone_ids_by_name), z) || local.private_dns_zone_rg_id != null)
      ])
      _table_zones_missing = !local.private_dns_zone_table_enabled ? tolist([]) : tolist([
        for z in pe._table_zone_names : z
        if strcontains(z, "{") || !(contains(keys(local.private_dns_zone_ids_by_name), z) || local.private_dns_zone_rg_id != null)
      ])
    })
  }

  # Final DNS zone ids per endpoint (null when no zone group is attached by the module).
  dns_zone_ids = {
    for k, pe in local.resolved : k => (
      pe.dns_zone_group_mode != "module" ? null :
      pe.private_dns_zone_group != null ? pe.private_dns_zone_group.private_dns_zone_ids :
      pe.auto_dns_zone_group && length(pe._table_zone_ids) > 0 ? pe._table_zone_ids :
      pe.auto_dns_zone_group && contains(keys(var.private_dns_zone_ids), pe._subresource) ? [var.private_dns_zone_ids[pe._subresource]] :
      null
    )
  }

  # The endpoints from both resources (module or none DNS mode, and policy DNS mode), by key.
  endpoints = merge(azurerm_private_endpoint.this, azurerm_private_endpoint.policy_dns)

  # Existing application security groups to join, one association per endpoint and list position.
  existing_asg_associations = {
    for item in flatten([
      for k, pe in local.resolved : [
        for i, id in pe.application_security_group_ids : { key = "${k}|${i}", endpoint = k, asg_id = id }
      ]
    ]) : item.key => item
  }
}
