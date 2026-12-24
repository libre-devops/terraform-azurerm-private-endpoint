<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform Azure Private Endpoint

Private endpoints with auto-derived names and private DNS zone groups looked up from the target's type.

[![CI](https://github.com/libre-devops/terraform-azurerm-private-endpoint/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azurerm-private-endpoint/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azurerm-private-endpoint?sort=semver&label=release)](https://github.com/libre-devops/terraform-azurerm-private-endpoint/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azurerm-private-endpoint)](./LICENSE)

---

## Overview

Private endpoints keyed by a logical name. The resource group is passed by id and parsed. Pairs with
the [private-dns-zone](https://github.com/libre-devops/terraform-azurerm-private-dns-zone) module for
the zones, and with the `keyvault`, `storage-account` and `network` modules to lock a PaaS resource
down to a subnet.

- **Names** - the target resource name is parsed from its connection id, so the endpoint defaults to
  `pep-<subresource>-<target>` and its NIC to `nic-pep-<subresource>-<target>` (both overridable). A
  default longer than the Azure limit (64 for the endpoint, 80 for the NIC) is trimmed and cut back to
  end with a letter, digit or underscore; names that already fit are never changed. A plan fails if
  two endpoints in one call resolve to the same name or NIC name (Azure names are case-insensitive),
  which is what happens with two endpoints to the same target and subresource from different vnets:
  name one of them.
- **DNS zone group from a zone table** - the module carries Microsoft's
  [private endpoint DNS table](https://learn.microsoft.com/azure/private-link/private-endpoint-dns)
  as data: target resource type and subresource to the list of zones the endpoint needs. Give it the
  resource group that holds your zones (`private_dns_zone_resource_group_id`, typically the hub's) and
  the zone ids are built by name, or a map of zone name to zone id (`private_dns_zone_ids_by_name`,
  the private-dns-zone module's `private_dns_zone_ids` output), or both. This covers targets that need
  several zones (Foundry Tools: 3, Azure Monitor private link scopes: 5, Azure Machine Learning: 2),
  subresource names shared between services (`Sql` on Cosmos DB and on Synapse, `account` on Foundry
  Tools, Purview, Maps and Video Indexer), and region-specific zones.
- **Azure Policy managed DNS** - `dns_zone_group_mode = "policy"` for landing zones where a
  DeployIfNotExists assignment adds the zone group after creation, so the next plan does not remove it.
- **Application security groups** - create one per endpoint (`create_asg`), join existing ones
  (`application_security_group_ids`), or both.
- **Per-endpoint overrides** - `location`, `tags` (merged over the module's), and `target_location`
  for region-specific zone names.
- **Outputs** for what you need after the apply: the NIC, every private IP, the custom DNS configs
  (FQDN to IPs, for custom or on-premises DNS), the zone ids attached, the zone records, the zone
  names an endpoint needs, and the zone table itself.

### DNS zone group

Each endpoint has a `dns_zone_group_mode`:

| Mode | Zone group | Use when |
| ---- | ---------- | -------- |
| `module` (default) | Managed by the module, from the sources below | Terraform owns DNS |
| `policy` | Added by Azure Policy after creation and left alone by Terraform | Azure Landing Zones style DeployIfNotExists DNS policies |
| `none` | None | DNS is custom or on-premises (use the `custom_dns_configs` and `private_dns_zone_names` outputs) |

In `module` mode the zone ids come from the first of these that gives any:

1. `private_dns_zone_group` on the endpoint (explicit zone ids).
2. With `auto_dns_zone_group = true`, the zone table: each zone name is resolved through
   `private_dns_zone_ids_by_name` first, then `private_dns_zone_resource_group_id`.
3. With `auto_dns_zone_group = true`, the subresource-keyed `private_dns_zone_ids` map (one zone per
   subresource, as in 5.0.0).
4. None, with a warning from the `endpoints_resolve_dns` check (manual connections and private link
   service targets are not warned about).

When the hub resource group is given, every zone the table lists for an endpoint must exist there or
the apply fails, which is better than an endpoint that resolves only some of its names. If the table
can resolve only some of an endpoint's zones (for example the name map holds one of the three Foundry
Tools zones), the module attaches those and the `endpoints_have_all_table_zones` check warns.

Alias connections carry no resource type, so the table cannot serve them: give them
`private_dns_zone_group` (or an entry in `private_dns_zone_ids`).

Region-specific zones are filled from `target_location`, which defaults to the endpoint's location:
`{regionName}` and `{region}` take the region name (`privatelink.uksouth.azmk8s.io`), `{regionCode}`
takes the Azure Backup geo code from a built-in list (`privatelink.uks.backup.windowsazure.com`).
Set `target_location` when the target is in another region from the endpoint, and to the paired
region for an `AzureBackup_secondary` endpoint. `private_dns_zone_region_codes` adds a geo code for a
region the list does not know yet.

The table covers commercial Azure. Left out on purpose: SQL Managed Instance (its zone embeds the
instance's DNS prefix), `Microsoft.Cache/redisEnterprise` (Azure Managed Redis and Azure Cache for
Redis Enterprise share the type and group id but not the zone), the Event Hubs and Service Bus
partitioned DNS zones, and zones Microsoft says not to deploy beside their parent zone. Add those, new
services, or Azure Government and 21Vianet zone names with `private_dns_zone_table_overrides`; the
`private_dns_zone_table` output shows the table with your overrides.

### DNS by Azure Policy

Terraform cannot switch `ignore_changes` per instance, so policy-mode endpoints are created by a
second resource, `azurerm_private_endpoint.policy_dns`, that ignores `private_dns_zone_group`. Every
other endpoint stays at `azurerm_private_endpoint.this`, so existing endpoints do not move. Moving an
existing endpoint from `module` to `policy` (or back) changes its address, so add a `moved` block to
the calling configuration or the endpoint is replaced:

```hcl
moved {
  from = module.private_endpoint.azurerm_private_endpoint.this["kv"]
  to   = module.private_endpoint.azurerm_private_endpoint.policy_dns["kv"]
}
```

### Region

A private endpoint must be in the same region as its subnet's virtual network. The module cannot read
the subnet's region without a data source (which would need read access at plan), so it does not check
this: set the endpoint's `location` to match a subnet in another region.

## Usage

```hcl
module "private_endpoint" {
  source  = "libre-devops/private-endpoint/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  # The resource group that holds the private DNS zones (typically the hub's).
  private_dns_zone_resource_group_id = module.hub_rg.ids[local.dns_rg_name]

  private_endpoints = {
    "kv" = {
      subnet_id           = module.network.subnet_ids[local.pe_subnet_name]
      auto_dns_zone_group = true
      private_service_connection = {
        private_connection_resource_id = module.keyvault.ids[local.kv_name]
        subresource_names              = ["vault"]
      }
    }

    # Foundry Tools: three zones from one entry.
    "ai" = {
      subnet_id           = module.network.subnet_ids[local.pe_subnet_name]
      auto_dns_zone_group = true
      private_service_connection = {
        private_connection_resource_id = module.ai_services.ids[local.ai_name]
        subresource_names              = ["account"]
      }
    }

    # Azure Policy adds this one's zone group.
    "blob" = {
      subnet_id                      = module.network.subnet_ids[local.pe_subnet_name]
      dns_zone_group_mode            = "policy"
      application_security_group_ids = [module.asg.ids[local.asg_name]]
      private_service_connection = {
        private_connection_resource_id = module.storage.ids[local.sa_name]
        subresource_names              = ["blob"]
      }
    }
  }
}
```

## Upgrading from 5.0.0

A 5.0.0 call plans the same endpoints, NICs, zone groups and ASGs (`tests/upgrade.tftest.hcl` holds
5.0.0's plan for one), and everything new is optional. Two checks are stricter:

- `request_message` on an automatic connection (`is_manual_connection = false`) is now a plan error.
  5.0.0 dropped it silently, so remove it.
- A name over 64 characters or a NIC name over 80 (the limits Azure documents) is now a plan error.

## Examples

- [`examples/minimal`](./examples/minimal) - a private endpoint to a storage account's blob service with
  an explicit DNS zone group.
- [`examples/complete`](./examples/complete) - a private endpoint whose DNS zone group is looked up from
  the zone table through a DNS resource group's id, with a created and an existing application
  security group and a per-endpoint tag.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `dns_zone_group_attached` | `azurerm_private_endpoint` | Give the endpoint a `private_dns_zone_group`, so that clients resolve the service to its private address and not the public one. Ignore this if Azure Policy adds the group, if DNS is handled elsewhere, or if the target has no privatelink zone. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just plan`, `just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform
policies and their tests; needs tfpolicy), and `just docs` (the plan/apply/destroy recipes mirror
the action, including the storage firewall dance; `just e2e` applies an example then always
destroys it, defaulting to `minimal`, so nothing is left running). Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in a table
here so the reason is auditable.

There are currently **no exceptions**: the module and its examples scan clean. A private endpoint
carries no security posture of its own (it is a network attachment), so there is nothing to waive.

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here recording the reason. Both the file and
the table are reviewed in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.0.0, < 6.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | >= 5.0.0, < 6.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_application_security_group.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/application_security_group) | resource |
| [azurerm_private_endpoint.policy_dns](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_endpoint) | resource |
| [azurerm_private_endpoint.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_endpoint) | resource |
| [azurerm_private_endpoint_application_security_group_association.existing](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_endpoint_application_security_group_association) | resource |
| [azurerm_private_endpoint_application_security_group_association.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_endpoint_application_security_group_association) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_location"></a> [location](#input\_location) | Azure region for the private endpoints (and any application security groups the module creates). An endpoint's own location overrides it. A private endpoint must be in the same region as its subnet's virtual network; the module cannot read the subnet's region without a data source, so it does not check this. | `string` | n/a | yes |
| <a name="input_private_dns_zone_ids"></a> [private\_dns\_zone\_ids](#input\_private\_dns\_zone\_ids) | Map of subresource name (for example vault, blob, file, sqlServer) to the private DNS zone id to use for it. Used for endpoints with auto\_dns\_zone\_group = true when the zone table resolves nothing for them (no private\_dns\_zone\_resource\_group\_id or private\_dns\_zone\_ids\_by\_name entry, an alias connection, or a target type the table does not know). One zone per subresource: for targets that need several zones or share a subresource name, use private\_dns\_zone\_resource\_group\_id or private\_dns\_zone\_ids\_by\_name instead. | `map(string)` | `{}` | no |
| <a name="input_private_dns_zone_ids_by_name"></a> [private\_dns\_zone\_ids\_by\_name](#input\_private\_dns\_zone\_ids\_by\_name) | Map of private DNS zone name (for example privatelink.vaultcore.azure.net) to its zone id, used by the zone table lookup for endpoints with auto\_dns\_zone\_group = true. An entry here wins over the id built from private\_dns\_zone\_resource\_group\_id. The private-dns-zone module's private\_dns\_zone\_ids output has this shape. | `map(string)` | `{}` | no |
| <a name="input_private_dns_zone_region_codes"></a> [private\_dns\_zone\_region\_codes](#input\_private\_dns\_zone\_region\_codes) | Map of region name (for example uksouth) to the Azure Backup geo code (for example uks) used to fill {regionCode} in zone table entries. Merged over the module's built-in list, so set it only for a region the module does not know yet or to correct one. | `map(string)` | `{}` | no |
| <a name="input_private_dns_zone_resource_group_id"></a> [private\_dns\_zone\_resource\_group\_id](#input\_private\_dns\_zone\_resource\_group\_id) | Resource id of the resource group that holds your private DNS zones (typically the hub's). Endpoints with auto\_dns\_zone\_group = true get the zone ids the zone table lists for their target type and subresource, built by name as <this id>/providers/Microsoft.Network/privateDnsZones/<zone>. Every zone the table lists for an endpoint must exist there, or the apply fails; use private\_dns\_zone\_ids\_by\_name to map zones that live elsewhere. | `string` | `null` | no |
| <a name="input_private_dns_zone_table_overrides"></a> [private\_dns\_zone\_table\_overrides](#input\_private\_dns\_zone\_table\_overrides) | Extra or replacement zone table entries: map of target resource type (for example Microsoft.Cache/redisEnterprise) to a map of subresource to the list of private DNS zone names an endpoint needs. Merged over the built-in table per type and subresource (case-insensitive), so an entry here replaces the built-in zones for that subresource only. Zone names may use {regionName}, {region} and {regionCode}. Use it for targets the table leaves out, new services, or Azure Government and 21Vianet zone names. | `map(map(list(string)))` | `{}` | no |
| <a name="input_private_endpoints"></a> [private\_endpoints](#input\_private\_endpoints) | Private endpoints to create, keyed by a logical name.<br/><br/>name defaults to pep-<subresource>-<target resource> (the target resource name is parsed from the<br/>connection id; the map key for alias connections), trimmed to 64 characters when longer, and<br/>custom\_network\_interface\_name to nic-pep-<...>, trimmed to 80. Names that already fit are not<br/>changed. Two endpoints in one call must not resolve to the same name or NIC name (for example two<br/>endpoints to the same target and subresource from different vnets): set name and<br/>custom\_network\_interface\_name on one of them.<br/><br/>location and tags: an endpoint's own location overrides the module's, and its tags are merged over<br/>the module's tags. target\_location is the target resource's region, used only to fill region<br/>specific zone names; it defaults to the endpoint's location (set it for a cross-region endpoint, or<br/>to the paired region for an AzureBackup\_secondary endpoint).<br/><br/>DNS, set by dns\_zone\_group\_mode:<br/>- module (default): the module manages the private DNS zone group. Precedence: private\_dns\_zone\_group<br/>  (explicit zone ids), then, with auto\_dns\_zone\_group = true, the zone table (target type and<br/>  subresource to zone names, resolved through private\_dns\_zone\_ids\_by\_name and<br/>  private\_dns\_zone\_resource\_group\_id), then the subresource-keyed private\_dns\_zone\_ids map, else none.<br/>  Alias connections carry no resource type, so the table cannot serve them.<br/>- policy: Azure Policy (for example the Azure Landing Zones DeployIfNotExists assignments) adds the<br/>  zone group after creation. The endpoint is created by a second resource that ignores changes to<br/>  the zone group, so the next plan does not remove it. Moving an existing endpoint between module and<br/>  policy needs a moved block in the calling configuration.<br/>- none: no zone group (DNS is handled elsewhere, for example custom DNS or conditional forwarders).<br/><br/>ASGs: create\_asg = true creates an application security group for the endpoint and joins it;<br/>application\_security\_group\_ids joins existing ones. Those associations are keyed by list position,<br/>so add new ids at the end rather than reordering.<br/><br/>request\_message is sent only with a manual connection (is\_manual\_connection = true), at most 140<br/>characters. | <pre>map(object({<br/>    subnet_id                      = string<br/>    name                           = optional(string)<br/>    custom_network_interface_name  = optional(string)<br/>    location                       = optional(string)<br/>    target_location                = optional(string)<br/>    tags                           = optional(map(string), {})<br/>    dns_zone_group_mode            = optional(string, "module")<br/>    auto_dns_zone_group            = optional(bool, false)<br/>    create_asg                     = optional(bool, false)<br/>    asg_name                       = optional(string)<br/>    application_security_group_ids = optional(list(string), [])<br/><br/>    private_service_connection = object({<br/>      name                              = optional(string)<br/>      is_manual_connection              = optional(bool, false)<br/>      private_connection_resource_id    = optional(string)<br/>      private_connection_resource_alias = optional(string)<br/>      subresource_names                 = optional(list(string))<br/>      # A private link service target takes NO subresource names (it is the one target kind<br/>      # without groupIds); set this instead of subresource_names to state the intent.<br/>      is_private_link_service = optional(bool, false)<br/>      request_message         = optional(string)<br/>    })<br/><br/>    private_dns_zone_group = optional(object({<br/>      name                 = optional(string, "default")<br/>      private_dns_zone_ids = list(string)<br/>    }))<br/><br/>    ip_configurations = optional(list(object({<br/>      name               = string<br/>      private_ip_address = string<br/>      subresource_name   = optional(string)<br/>      member_name        = optional(string)<br/>    })), [])<br/>  }))</pre> | `{}` | no |
| <a name="input_resource_group_id"></a> [resource\_group\_id](#input\_resource\_group\_id) | Resource id of the resource group to create the private endpoints in. The name and subscription are parsed from it (pass the rg module's ids output). | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to apply to the private endpoints and the application security groups the module creates. An endpoint's own tags are merged over these. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_application_security_group_ids"></a> [application\_security\_group\_ids](#output\_application\_security\_group\_ids) | Map of endpoint key to the application security group id (only endpoints with create\_asg). |
| <a name="output_attached_private_dns_zone_ids"></a> [attached\_private\_dns\_zone\_ids](#output\_attached\_private\_dns\_zone\_ids) | Map of endpoint key to the private DNS zone ids in its zone group, as Terraform last read them: the zones the module attached, or for dns\_zone\_group\_mode policy the zones Azure Policy added (seen after a refresh). Empty when there is no zone group. |
| <a name="output_custom_dns_configs"></a> [custom\_dns\_configs](#output\_custom\_dns\_configs) | Map of endpoint key to its custom DNS configs: each FQDN and the private IPs it must resolve to. These are the records to create when DNS is not Azure private DNS (for example a custom or on-premises DNS server). Azure leaves this empty for FQDNs it registers in an attached private DNS zone (see private\_dns\_zone\_configs). |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of endpoint key to the private endpoint id. |
| <a name="output_ids_zipmap"></a> [ids\_zipmap](#output\_ids\_zipmap) | Map of endpoint key to a { name, id } object, for passing where both are needed together. |
| <a name="output_names"></a> [names](#output\_names) | Map of endpoint key to the private endpoint's actual name (pep-<subresource>-<resource> when auto-derived). |
| <a name="output_network_interfaces"></a> [network\_interfaces](#output\_network\_interfaces) | Map of endpoint key to the network interface Azure created for the endpoint, as { id, name }. |
| <a name="output_private_dns_zone_configs"></a> [private\_dns\_zone\_configs](#output\_private\_dns\_zone\_configs) | Map of endpoint key to its private DNS zone group block (name, id and private\_dns\_zone\_ids), empty when no zone group is attached. The records Azure created are in private\_dns\_zone\_records. |
| <a name="output_private_dns_zone_names"></a> [private\_dns\_zone\_names](#output\_private\_dns\_zone\_names) | Map of endpoint key to the private DNS zone names the zone table lists for its target type and subresource, with region placeholders filled (empty for alias connections and targets the table does not know). Use it to create the zones, or conditional forwarders when DNS is not Azure private DNS. |
| <a name="output_private_dns_zone_records"></a> [private\_dns\_zone\_records](#output\_private\_dns\_zone\_records) | Map of endpoint key to the records Azure created in its private DNS zones: per zone, the zone id and its record sets (name, fqdn, type, ttl and ip\_addresses). |
| <a name="output_private_dns_zone_table"></a> [private\_dns\_zone\_table](#output\_private\_dns\_zone\_table) | The zone table the module uses: target resource type (lower case, for example microsoft.keyvault/vaults) to subresource (lower case) to the private DNS zone names an endpoint needs, with private\_dns\_zone\_table\_overrides merged in. Zone names may hold {regionname}, {region} and {regioncode} placeholders. Commercial Azure only. |
| <a name="output_private_ip_addresses"></a> [private\_ip\_addresses](#output\_private\_ip\_addresses) | Map of endpoint key to the endpoint's primary private IP address. |
| <a name="output_private_ip_addresses_all"></a> [private\_ip\_addresses\_all](#output\_private\_ip\_addresses\_all) | Map of endpoint key to every private IP address the endpoint uses: the primary, any static ip\_configuration addresses, and the addresses in its custom DNS configs and private DNS zone record sets (targets such as Cosmos DB or Azure Monitor use several). |
| <a name="output_resource_group_name"></a> [resource\_group\_name](#output\_resource\_group\_name) | Resource group name parsed from resource\_group\_id. |
| <a name="output_subscription_id"></a> [subscription\_id](#output\_subscription\_id) | Subscription id parsed from resource\_group\_id. |
| <a name="output_tags"></a> [tags](#output\_tags) | The module-level tags (an endpoint's own tags are merged over these on that endpoint). |
<!-- END_TF_DOCS -->
