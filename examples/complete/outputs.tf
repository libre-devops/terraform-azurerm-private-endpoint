output "application_security_group_ids" {
  description = "The application security group ids created for the endpoints."
  value       = module.private_endpoint.application_security_group_ids
}

output "attached_private_dns_zone_ids" {
  description = "Map of endpoint key to the private DNS zone ids in its zone group."
  value       = module.private_endpoint.attached_private_dns_zone_ids
}

output "network_interfaces" {
  description = "Map of endpoint key to the endpoint's network interface id and name."
  value       = module.private_endpoint.network_interfaces
}

output "private_dns_zone_names" {
  description = "Map of endpoint key to the private DNS zone names the zone table lists for it."
  value       = module.private_endpoint.private_dns_zone_names
}

output "private_endpoint_ids" {
  description = "Map of endpoint key to private endpoint id."
  value       = module.private_endpoint.ids
}

output "private_endpoint_names" {
  description = "Map of endpoint key to the auto-derived private endpoint name."
  value       = module.private_endpoint.names
}

output "tags" {
  description = "The tags applied to the resources."
  value       = module.tags.tags
}
