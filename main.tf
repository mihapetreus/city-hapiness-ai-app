terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~>3.0"
    }
  }
}

provider "azurerm" {
  features {}
}

resource "azurerm_resource_group" "rg" {
  name     = "CityHappinessProject-RG"
  location = "North Europe"
}

resource "azurerm_cosmosdb_account" "db_account" {
  name                = "city-happiness-db-mihaela"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  offer_type          = "Standard"
  kind                = "GlobalDocumentDB"
  capabilities {
    name = "EnableServerless"
  }
  consistency_policy {
    consistency_level = "Session"
  }
  geo_location {
    location          = azurerm_resource_group.rg.location
    failover_priority = 0
  }
}

resource "azurerm_cosmosdb_sql_database" "db" {
  name                = "CityData"
  resource_group_name = azurerm_resource_group.rg.name
  account_name        = azurerm_cosmosdb_account.db_account.name
}

resource "azurerm_cosmosdb_sql_container" "container" {
  name                = "Cities"
  resource_group_name = azurerm_resource_group.rg.name
  account_name        = azurerm_cosmosdb_account.db_account.name
  database_name       = azurerm_cosmosdb_sql_database.db.name
  partition_key_path  = "/City"
}

resource "azurerm_cognitive_account" "openai" {
  name                = "city-happiness-openai-mihaela"
  location            = "Sweden Central"
  resource_group_name = azurerm_resource_group.rg.name
  kind                = "OpenAI"
  sku_name            = "S0"
}

# We still need the app service plan for the Container App Environment
resource "azurerm_service_plan" "app_plan" {
  name                = "city-happiness-app-plan"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  os_type             = "Linux"
  sku_name            = "S1" # We keep the scaled-up S1 plan
}

# CONTAINER REGISTRY
resource "azurerm_container_registry" "acr" {
  name                = "cityhappinessacrmihaela"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  sku                 = "Basic"
  admin_enabled       = true
}

# CONTAINER APP ENVIRONMENT
resource "azurerm_container_app_environment" "cae" {
  name                = "city-happiness-cae"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
}

# THE CONTAINER APP
resource "azurerm_container_app" "ca" {
  name                         = "city-happiness-container-app"
  container_app_environment_id = azurerm_container_app_environment.cae.id
  resource_group_name          = azurerm_resource_group.rg.name
  revision_mode                = "Single"

  registry {
    server               = azurerm_container_registry.acr.login_server
    username             = azurerm_container_registry.acr.admin_username
    password_secret_name = "acr-password"
  }

  secret {
    name  = "acr-password"
    value = azurerm_container_registry.acr.admin_password
  }
  secret {
    name  = "cosmos-db-endpoint"
    value = azurerm_cosmosdb_account.db_account.endpoint
  }
  secret {
    name  = "cosmos-db-key"
    value = azurerm_cosmosdb_account.db_account.primary_key
  }
  secret {
    name  = "azure-openai-endpoint"
    value = azurerm_cognitive_account.openai.endpoint
  }
  secret {
    name  = "azure-openai-api-key"
    value = azurerm_cognitive_account.openai.primary_access_key
  }

  template {
    container {
      name   = "city-happiness-app-container"
      image  = "${azurerm_container_registry.acr.login_server}/city-happiness-app:latest"
      cpu    = 0.25
      memory = "0.5Gi"

      env {
        name        = "COSMOS_DB_ENDPOINT"
        secret_name = "cosmos-db-endpoint"
      }
      env {
        name        = "COSMOS_DB_KEY"
        secret_name = "cosmos-db-key"
      }
      env {
        name        = "AZURE_OPENAI_ENDPOINT"
        secret_name = "azure-openai-endpoint"
      }
      env {
        name        = "AZURE_OPENAI_API_KEY"
        secret_name = "azure-openai-api-key"
      }
      env {
        name  = "AZURE_OPENAI_DEPLOYMENT_NAME"
        value = "gpt-35-turbo"
      }
    }
  }

  ingress {
    external_enabled = true
    target_port      = 8000
    transport        = "http"

    traffic_weight {
      percentage      = 100
      latest_revision = true
    }
  }
}

# Output the final URL
output "container_app_url" {
  value = azurerm_container_app.ca.latest_revision_fqdn
}