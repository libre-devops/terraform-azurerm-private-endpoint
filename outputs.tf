output "application_security_group_ids" {
  description = "Map of endpoint key to the application security group id (only endpoints with create_asg)."
  value       = { for k, a in azurerm_application_security_group.this : k => a.id }
}

output "attached_private_dns_zone_ids" {
  description = "Map of endpoint key to the private DNS zone ids in its zone group, as Terraform last read them: the zones the module attached, or for dns_zone_group_mode policy the zones Azure Policy added (seen after a refresh). Empty when there is no zone group."
  value       = { for k, p in local.endpoints : k => try(p.private_dns_zone_group[0].private_dns_zone_ids, []) }
}

output "custom_dns_configs" {
  description = "Map of endpoint key to its custom DNS configs: each FQDN and the private IPs it must resolve to. These are the records to create when DNS is not Azure private DNS (for example a custom or on-premises DNS server). Azure leaves this empty for FQDNs it registers in an attached private DNS zone (see private_dns_zone_configs)."
  value       = { for k, p in local.endpoints : k => p.custom_dns_configs }
}

output "ids" {
  description = "Map of endpoint key to the private endpoint id."
  value       = { for k, p in local.endpoints : k => p.id }
}

output "ids_zipmap" {
  description = "Map of endpoint key to a { name, id } object, for passing where both are needed together."
  value       = { for k, p in local.endpoints : k => { name = p.name, id = p.id } }
}

output "names" {
  description = "Map of endpoint key to the private endpoint's actual name (pep-<subresource>-<resource> when auto-derived)."
  value       = { for k, p in local.endpoints : k => p.name }
}

output "network_interfaces" {
  description = "Map of endpoint key to the network interface Azure created for the endpoint, as { id, name }."
  value = {
    for k, p in local.endpoints : k => {
      id   = try(p.network_interface[0].id, null)
      name = try(p.network_interface[0].name, p.custom_network_interface_name)
    }
  }
}

output "private_dns_zone_configs" {
  description = "Map of endpoint key to its private DNS zone group block (name, id and private_dns_zone_ids), empty when no zone group is attached. The records Azure created are in private_dns_zone_records."
  value       = { for k, p in local.endpoints : k => p.private_dns_zone_group }
}

output "private_dns_zone_names" {
  description = "Map of endpoint key to the private DNS zone names the zone table lists for its target type and subresource, with region placeholders filled (empty for alias connections and targets the table does not know). Use it to create the zones, or conditional forwarders when DNS is not Azure private DNS."
  value       = { for k, pe in local.resolved : k => pe._table_zone_names }
}

output "private_dns_zone_records" {
  description = "Map of endpoint key to the records Azure created in its private DNS zones: per zone, the zone id and its record sets (name, fqdn, type, ttl and ip_addresses)."
  value       = { for k, p in local.endpoints : k => p.private_dns_zone_configs }
}

output "private_dns_zone_table" {
  description = "The zone table the module uses: target resource type (lower case, for example microsoft.keyvault/vaults) to subresource (lower case) to the private DNS zone names an endpoint needs, with private_dns_zone_table_overrides merged in. Zone names may hold {regionname}, {region} and {regioncode} placeholders. Commercial Azure only."
  value       = local.private_dns_zone_table
}

output "private_ip_addresses" {
  description = "Map of endpoint key to the endpoint's primary private IP address."
  value       = { for k, p in local.endpoints : k => try(p.private_service_connection[0].private_ip_address, null) }
}

output "private_ip_addresses_all" {
  description = "Map of endpoint key to every private IP address the endpoint uses: the primary, any static ip_configuration addresses, and the addresses in its custom DNS configs and private DNS zone record sets (targets such as Cosmos DB or Azure Monitor use several)."
  value = {
    for k, p in local.endpoints : k => distinct(compact(concat(
      [try(p.private_service_connection[0].private_ip_address, null)],
      [for c in p.ip_configuration : c.private_ip_address],
      flatten([for c in p.custom_dns_configs : c.ip_addresses]),
      flatten([for z in p.private_dns_zone_configs : [for r in z.record_sets : r.ip_addresses]]),
    )))
  }
}

output "resource_group_name" {
  description = "Resource group name parsed from resource_group_id."
  value       = local.resource_group_name
}

output "subscription_id" {
  description = "Subscription id parsed from resource_group_id."
  value       = local.rg.subscription_id
}

output "tags" {
  description = "The module-level tags (an endpoint's own tags are merged over these on that endpoint)."
  value       = var.tags
}
