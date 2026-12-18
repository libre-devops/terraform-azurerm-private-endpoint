# Private DNS zone table: target resource type -> subresource (group id) -> the privatelink zone names
# an endpoint to it needs. Commercial (public) Azure only, taken from
# https://learn.microsoft.com/azure/private-link/private-endpoint-dns (checked 18 Dec 2026).
#
# Keys are lower case: the resource type as Microsoft.<Provider>/<type> from the connection id, and the
# subresource as the group id. Lookups lower-case both, so callers can use the casing Azure documents.
#
# Placeholders are filled per endpoint from target_location (default: the endpoint's location):
#   {regionName} and {region}: the region name, for example uksouth
#   {regionCode}: the Azure Backup geo code, for example uks (local.private_dns_zone_region_codes)
#
# Left out on purpose (use private_dns_zone_group, or add them with private_dns_zone_table_overrides):
#   - Microsoft.Sql/managedInstances: the zone embeds the instance's DNS prefix (privatelink.{dnsPrefix}.database.windows.net).
#   - Microsoft.Cache/redisEnterprise: Azure Managed Redis (privatelink.redis.azure.net) and Azure Cache for Redis
#     Enterprise (privatelink.redisenterprise.cache.azure.net) share the type and group id, so the id cannot tell them apart.
#   - Zones Microsoft says not to deploy next to their parent zone when Azure private DNS is used:
#     {regionName}.data.privatelink.azurecr.io and scm.privatelink.azurewebsites.net.
#   - The partitioned DNS zones for Event Hubs and Service Bus (privatelink.eventhubs.azure.net,
#     privatelink.servicebus.azure.net): they depend on the namespace's rollout phase.
#   - The alternatives that need caller data: {subzone}.privatelink.{regionName}.azmk8s.io (AKS custom subzone) and
#     privatelink.{partitionId}.azurestaticapps.net.
#
# Azure Government and Azure operated by 21Vianet use other zone suffixes and are not in the table yet;
# supply their entries through private_dns_zone_table_overrides.

locals {
  private_dns_zone_table_builtin = {
    # AI and machine learning
    "microsoft.machinelearningservices/workspaces" = {
      "amlworkspace" = ["privatelink.api.azureml.ms", "privatelink.notebooks.azure.net"]
    }
    "microsoft.machinelearningservices/registries" = {
      "amlregistry" = ["privatelink.api.azureml.ms"]
    }
    "microsoft.cognitiveservices/accounts" = {
      "account" = ["privatelink.cognitiveservices.azure.com", "privatelink.openai.azure.com", "privatelink.services.ai.azure.com"]
    }
    "microsoft.botservice/botservices" = {
      "bot"   = ["privatelink.directline.botframework.com"]
      "token" = ["privatelink.token.botframework.com"]
    }

    # Analytics
    "microsoft.synapse/workspaces" = {
      "sql"         = ["privatelink.sql.azuresynapse.net"]
      "sqlondemand" = ["privatelink.sql.azuresynapse.net"]
      "dev"         = ["privatelink.dev.azuresynapse.net"]
    }
    "microsoft.synapse/privatelinkhubs" = {
      "web" = ["privatelink.azuresynapse.net"]
    }
    "microsoft.eventhub/namespaces" = {
      "namespace" = ["privatelink.servicebus.windows.net"]
    }
    "microsoft.datafactory/factories" = {
      "datafactory" = ["privatelink.datafactory.azure.net"]
      "portal"      = ["privatelink.adf.azure.com"]
    }
    "microsoft.hdinsight/clusters" = {
      "gateway"  = ["privatelink.azurehdinsight.net"]
      "headnode" = ["privatelink.azurehdinsight.net"]
    }
    "microsoft.kusto/clusters" = {
      "cluster" = ["privatelink.{regionName}.kusto.windows.net", "privatelink.blob.core.windows.net", "privatelink.queue.core.windows.net", "privatelink.table.core.windows.net"]
    }
    "microsoft.powerbi/privatelinkservicesforpowerbi" = {
      "tenant" = ["privatelink.analysis.windows.net", "privatelink.pbidedicated.windows.net", "privatelink.prod.powerquery.microsoft.com"]
    }
    "microsoft.databricks/workspaces" = {
      "databricks_ui_api"      = ["privatelink.azuredatabricks.net"]
      "browser_authentication" = ["privatelink.azuredatabricks.net"]
    }
    "microsoft.fabric/privatelinkservicesforfabric" = {
      "workspace" = ["privatelink.fabric.microsoft.com"]
    }

    # Compute
    "microsoft.batch/batchaccounts" = {
      "batchaccount"   = ["privatelink.batch.azure.com"]
      "nodemanagement" = ["privatelink.batch.azure.com"]
    }
    "microsoft.desktopvirtualization/workspaces" = {
      "global" = ["privatelink-global.wvd.microsoft.com"]
      "feed"   = ["privatelink.wvd.microsoft.com"]
    }
    "microsoft.desktopvirtualization/hostpools" = {
      "connection" = ["privatelink.wvd.microsoft.com"]
    }

    # Containers
    "microsoft.containerservice/managedclusters" = {
      "management" = ["privatelink.{regionName}.azmk8s.io"]
    }
    "microsoft.app/managedenvironments" = {
      "managedenvironments" = ["privatelink.{regionName}.azurecontainerapps.io"]
    }
    "microsoft.containerregistry/registries" = {
      "registry" = ["privatelink.azurecr.io"]
    }

    # Databases
    "microsoft.sql/servers" = {
      "sqlserver" = ["privatelink.database.windows.net"]
    }
    "microsoft.documentdb/databaseaccounts" = {
      "sql"          = ["privatelink.documents.azure.com"]
      "sqldedicated" = ["privatelink.sqlx.cosmos.azure.com"]
      "mongodb"      = ["privatelink.mongo.cosmos.azure.com"]
      "cassandra"    = ["privatelink.cassandra.cosmos.azure.com"]
      "gremlin"      = ["privatelink.gremlin.cosmos.azure.com"]
      "table"        = ["privatelink.table.cosmos.azure.com"]
      "analytical"   = ["privatelink.analytics.cosmos.azure.com"]
    }
    "microsoft.dbforpostgresql/servergroupsv2" = {
      "coordinator" = ["privatelink.postgres.cosmos.azure.com"]
    }
    "microsoft.documentdb/mongoclusters" = {
      "mongocluster" = ["privatelink.mongocluster.cosmos.azure.com"]
    }
    "microsoft.dbforpostgresql/servers" = {
      "postgresqlserver" = ["privatelink.postgres.database.azure.com"]
    }
    "microsoft.dbforpostgresql/flexibleservers" = {
      "postgresqlserver" = ["privatelink.postgres.database.azure.com"]
    }
    "microsoft.dbformysql/servers" = {
      "mysqlserver" = ["privatelink.mysql.database.azure.com"]
    }
    "microsoft.dbformysql/flexibleservers" = {
      "mysqlserver" = ["privatelink.mysql.database.azure.com"]
    }
    "microsoft.dbformariadb/servers" = {
      "mariadbserver" = ["privatelink.mariadb.database.azure.com"]
    }
    "microsoft.cache/redis" = {
      "rediscache" = ["privatelink.redis.cache.windows.net"]
    }

    # Hybrid and multicloud
    "microsoft.hybridcompute/privatelinkscopes" = {
      "hybridcompute" = ["privatelink.his.arc.azure.com", "privatelink.guestconfiguration.azure.com", "privatelink.dp.kubernetesconfiguration.azure.com"]
    }

    # Integration
    "microsoft.servicebus/namespaces" = {
      "namespace" = ["privatelink.servicebus.windows.net"]
    }
    "microsoft.eventgrid/topics" = {
      "topic" = ["privatelink.eventgrid.azure.net"]
    }
    "microsoft.eventgrid/domains" = {
      "domain" = ["privatelink.eventgrid.azure.net"]
    }
    "microsoft.eventgrid/namespaces" = {
      "topic"      = ["privatelink.eventgrid.azure.net"]
      "topicspace" = ["privatelink.ts.eventgrid.azure.net"]
    }
    "microsoft.eventgrid/partnernamespaces" = {
      "partnernamespace" = ["privatelink.eventgrid.azure.net"]
    }
    "microsoft.apimanagement/service" = {
      "gateway" = ["privatelink.azure-api.net"]
    }
    "microsoft.healthcareapis/workspaces" = {
      "healthcareworkspace" = ["privatelink.azurehealthcareapis.com", "privatelink.dicom.azurehealthcareapis.com"]
    }

    # Internet of Things
    "microsoft.devices/iothubs" = {
      "iothub" = ["privatelink.azure-devices.net", "privatelink.servicebus.windows.net"]
    }
    "microsoft.devices/provisioningservices" = {
      "iotdps" = ["privatelink.azure-devices-provisioning.net"]
    }
    "microsoft.deviceupdate/accounts" = {
      "deviceupdate" = ["privatelink.api.adu.microsoft.com"]
    }
    "microsoft.iotcentral/iotapps" = {
      "iotapp" = ["privatelink.azureiotcentral.com", "privatelink.azure-devices.net", "privatelink.servicebus.windows.net", "privatelink.azure-devices-provisioning.net"]
    }
    "microsoft.digitaltwins/digitaltwinsinstances" = {
      "api" = ["privatelink.digitaltwins.azure.net"]
    }

    # Media
    "microsoft.media/mediaservices" = {
      "keydelivery"       = ["privatelink.media.azure.net"]
      "liveevent"         = ["privatelink.media.azure.net"]
      "streamingendpoint" = ["privatelink.media.azure.net"]
    }
    "microsoft.videoindexer/accounts" = {
      "account" = ["privatelink.api.videoindexer.ai"]
    }

    # Management and governance
    "microsoft.automation/automationaccounts" = {
      "webhook"            = ["privatelink.azure-automation.net"]
      "dscandhybridworker" = ["privatelink.azure-automation.net"]
    }
    "microsoft.recoveryservices/vaults" = {
      "azurebackup"           = ["privatelink.{regionCode}.backup.windowsazure.com", "privatelink.blob.core.windows.net", "privatelink.queue.core.windows.net"]
      "azurebackup_secondary" = ["privatelink.{regionCode}.backup.windowsazure.com", "privatelink.blob.core.windows.net", "privatelink.queue.core.windows.net"]
      "azuresiterecovery"     = ["privatelink.siterecovery.windowsazure.com"]
    }
    "microsoft.insights/privatelinkscopes" = {
      "azuremonitor" = ["privatelink.monitor.azure.com", "privatelink.oms.opinsights.azure.com", "privatelink.ods.opinsights.azure.com", "privatelink.agentsvc.azure-automation.net", "privatelink.blob.core.windows.net"]
    }
    "microsoft.purview/accounts" = {
      "account"  = ["privatelink.purview.azure.com"]
      "portal"   = ["privatelink.purviewstudio.azure.com"]
      "platform" = ["privatelink.purview-service.microsoft.com"]
    }
    "microsoft.migrate/migrateprojects" = {
      "default" = ["privatelink.prod.migration.windowsazure.com"]
    }
    "microsoft.migrate/assessmentprojects" = {
      "default" = ["privatelink.prod.migration.windowsazure.com"]
    }
    "microsoft.authorization/resourcemanagementprivatelinks" = {
      "resourcemanagement" = ["privatelink.azure.com"]
    }
    "microsoft.dashboard/grafana" = {
      "grafana" = ["privatelink.grafana.azure.com"]
    }
    "microsoft.monitor/accounts" = {
      "prometheusmetrics" = ["privatelink.{region}.prometheus.monitor.azure.com"]
    }

    # Security
    "microsoft.keyvault/vaults" = {
      "vault" = ["privatelink.vaultcore.azure.net"]
    }
    "microsoft.keyvault/managedhsms" = {
      "managedhsm" = ["privatelink.managedhsm.azure.net"]
    }
    "microsoft.appconfiguration/configurationstores" = {
      "configurationstores" = ["privatelink.azconfig.io"]
    }
    "microsoft.attestation/attestationproviders" = {
      "standard" = ["privatelink.attest.azure.net"]
    }

    # Storage
    "microsoft.storage/storageaccounts" = {
      "blob"            = ["privatelink.blob.core.windows.net"]
      "blob_secondary"  = ["privatelink.blob.core.windows.net"]
      "table"           = ["privatelink.table.core.windows.net"]
      "table_secondary" = ["privatelink.table.core.windows.net"]
      "queue"           = ["privatelink.queue.core.windows.net"]
      "queue_secondary" = ["privatelink.queue.core.windows.net"]
      "file"            = ["privatelink.file.core.windows.net"]
      "web"             = ["privatelink.web.core.windows.net"]
      "web_secondary"   = ["privatelink.web.core.windows.net"]
      "dfs"             = ["privatelink.dfs.core.windows.net"]
      "dfs_secondary"   = ["privatelink.dfs.core.windows.net"]
    }
    "microsoft.storagesync/storagesyncservices" = {
      "afs" = ["privatelink.afs.azure.net"]
    }
    "microsoft.compute/diskaccesses" = {
      "disks" = ["privatelink.blob.core.windows.net"]
    }
    "microsoft.elasticsan/elasticsans" = {
      "volumegroup" = ["privatelink.blob.core.windows.net"]
    }
    "microsoft.fileshares/fileshares" = {
      "fileshare" = ["privatelink.file.core.windows.net"]
    }

    # Web
    "microsoft.search/searchservices" = {
      "searchservice" = ["privatelink.search.windows.net"]
    }
    "microsoft.relay/namespaces" = {
      "namespace" = ["privatelink.servicebus.windows.net"]
    }
    # Deployment slots connect to the site with the group id sites-<slot>; the lookup maps those to sites.
    "microsoft.web/sites" = {
      "sites" = ["privatelink.azurewebsites.net"]
    }
    "microsoft.signalrservice/signalr" = {
      "signalr" = ["privatelink.service.signalr.net"]
    }
    "microsoft.web/staticsites" = {
      "staticsites" = ["privatelink.azurestaticapps.net"]
    }
    "microsoft.maps/accounts" = {
      "account" = ["privatelink.account.maps.azure.com"]
    }
    "microsoft.signalrservice/webpubsub" = {
      "webpubsub" = ["privatelink.webpubsub.azure.com"]
    }
  }

  # Region name -> Azure Backup geo code, for {regionCode}. From the Azure Backup geo-code list
  # (https://learn.microsoft.com/azure/backup/scripts/geo-code-list), region display names turned into
  # region names (lower case, no spaces). Government and 21Vianet regions are included for callers who
  # add those clouds' zones through private_dns_zone_table_overrides. private_dns_zone_region_codes
  # adds or overrides entries.
  private_dns_zone_region_codes_builtin = {
    "australiacentral"   = "acl"
    "australiacentral2"  = "acl2"
    "australiaeast"      = "ae"
    "australiasoutheast" = "ase"
    "brazilsouth"        = "brs"
    "brazilsoutheast"    = "bse"
    "canadacentral"      = "cnc"
    "canadaeast"         = "cne"
    "centralindia"       = "inc"
    "centralus"          = "cus"
    "centraluseuap"      = "ccy"
    "chilecentral"       = "clc"
    "chinaeast"          = "sha"
    "chinaeast2"         = "sha2"
    "chinaeast3"         = "sha3"
    "chinanorth"         = "bjb"
    "chinanorth2"        = "bjb2"
    "chinanorth3"        = "bjb3"
    "eastasia"           = "ea"
    "eastus"             = "eus"
    "eastus2"            = "eus2"
    "eastus2euap"        = "ecy"
    "francecentral"      = "frc"
    "francesouth"        = "frs"
    "germanynorth"       = "gn"
    "germanywestcentral" = "gwc"
    "indonesiacentral"   = "idc"
    "israelcentral"      = "ilc"
    "italynorth"         = "itn"
    "japaneast"          = "jpe"
    "japanwest"          = "jpw"
    "jioindiacentral"    = "jic"
    "jioindiawest"       = "jiw"
    "koreacentral"       = "krc"
    "koreasouth"         = "krs"
    "malaysiasouth"      = "mys"
    "malaysiawest"       = "myw"
    "mexicocentral"      = "mxc"
    "newzealandnorth"    = "nzn"
    "northcentralus"     = "ncus"
    "northeurope"        = "ne"
    "norwayeast"         = "nwe"
    "norwaywest"         = "nww"
    "polandcentral"      = "plc"
    "qatarcentral"       = "qac"
    "southafricanorth"   = "san"
    "southafricawest"    = "saw"
    "southcentralus"     = "scus"
    "southeastasia"      = "sea"
    "southeastus"        = "use"
    "southindia"         = "ins"
    "spaincentral"       = "spc"
    "swedencentral"      = "sdc"
    "swedensouth"        = "sds"
    "switzerlandnorth"   = "szn"
    "switzerlandwest"    = "szw"
    "taiwannorth"        = "twn"
    "taiwannorthwest"    = "twnr"
    "uaecentral"         = "uac"
    "uaenorth"           = "uan"
    "uksouth"            = "uks"
    "ukwest"             = "ukw"
    "usdodcentral"       = "udc"
    "usdodeast"          = "ude"
    "usgovarizona"       = "uga"
    "usgovtexas"         = "ugt"
    "usgovvirginia"      = "ugv"
    "westcentralus"      = "wcus"
    "westeurope"         = "we"
    "westindia"          = "inw"
    "westus"             = "wus"
    "westus2"            = "wus2"
    "westus3"            = "wus3"
  }
}
