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
