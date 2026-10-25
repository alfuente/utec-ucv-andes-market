// =============================================================================
// Andes Market · infraestructura Azure (referencia para análisis)
// AKS + ACR + Azure SQL + Storage + Key Vault + Application Gateway (WAF)
// Archivo de REFERENCIA para análisis con Checkov y revisión en el curso: no está pensado para desplegarse
// tal cual. Azure ya retiró o está retirando TLS 1.0/1.1 en varios servicios, por lo que algunas
// propiedades podrían ser rechazadas al desplegar.
// =============================================================================

@description('Región de los recursos')
param location string = resourceGroup().location

@description('Prefijo de nombres')
param prefijo string = 'andes'

@description('Clave del administrador de Azure SQL')
@secure()
param sqlAdminPassword string

@description('Certificado TLS del sitio en formato PFX (base64)')
@secure()
param certificadoPfx string

@description('Clave del certificado PFX')
@secure()
param certificadoPassword string

@description('IP privada del balanceador interno del ingress NGINX en AKS')
param ingressIp string = '10.10.0.250'

var sufijo = uniqueString(resourceGroup().id)
var etiquetas = {
  sistema: 'andes-market'
  ambiente: 'produccion'
}

// ----------------------------------------------------------------- red
resource vnet 'Microsoft.Network/virtualNetworks@2023-11-01' = {
  name: 'vnet-${prefijo}'
  location: location
  tags: etiquetas
  properties: {
    addressSpace: {
      addressPrefixes: [ '10.10.0.0/16' ]
    }
    subnets: [
      {
        name: 'snet-aks'
        properties: {
          addressPrefix: '10.10.0.0/20'
        }
      }
      {
        name: 'snet-appgw'
        properties: {
          addressPrefix: '10.10.16.0/24'
        }
      }
    ]
  }
}

// ----------------------------------------------------- registro de imágenes
resource acr 'Microsoft.ContainerRegistry/registries@2023-07-01' = {
  name: 'acr${prefijo}${sufijo}'
  location: location
  tags: etiquetas
  sku: {
    name: 'Basic'
  }
  properties: {
    adminUserEnabled: true
    publicNetworkAccess: 'Enabled'
  }
}

// ------------------------------------------------------------------- AKS
resource aks 'Microsoft.ContainerService/managedClusters@2024-02-01' = {
  name: 'aks-${prefijo}'
  location: location
  tags: etiquetas
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    dnsPrefix: 'aks-${prefijo}'
    enableRBAC: true
    disableLocalAccounts: false
    agentPoolProfiles: [
      {
        name: 'sistema'
        mode: 'System'
        count: 2
        vmSize: 'Standard_D4s_v5'
        osType: 'Linux'
        vnetSubnetID: vnet.properties.subnets[0].id
      }
    ]
    networkProfile: {
      networkPlugin: 'azure'
      loadBalancerSku: 'standard'
    }
    apiServerAccessProfile: {
      enablePrivateCluster: false
    }
    addonProfiles: {
      azureKeyvaultSecretsProvider: {
        enabled: true
      }
    }
  }
}

// --------------------------------------------------------------- Azure SQL
resource sql 'Microsoft.Sql/servers@2023-05-01-preview' = {
  name: 'sql-${prefijo}-${sufijo}'
  location: location
  tags: etiquetas
  properties: {
    administratorLogin: 'andes_admin'
    administratorLoginPassword: sqlAdminPassword
    publicNetworkAccess: 'Enabled'
    minimalTlsVersion: '1.0'
  }
}

resource sqlDb 'Microsoft.Sql/servers/databases@2023-05-01-preview' = {
  parent: sql
  name: 'andesmarket'
  location: location
  tags: etiquetas
  sku: {
    name: 'S0'
  }
}

resource sqlFirewall 'Microsoft.Sql/servers/firewallRules@2023-05-01-preview' = {
  parent: sql
  name: 'permitir-todo'
  properties: {
    startIpAddress: '0.0.0.0'
    endIpAddress: '255.255.255.255'
  }
}

// --------------------------------------------------------- almacenamiento
resource storage 'Microsoft.Storage/storageAccounts@2023-01-01' = {
  name: 'st${prefijo}${sufijo}'
  location: location
  tags: etiquetas
  sku: {
    name: 'Standard_LRS'
  }
  kind: 'StorageV2'
  properties: {
    allowBlobPublicAccess: true
    minimumTlsVersion: 'TLS1_0'
    supportsHttpsTrafficOnly: false
    allowSharedKeyAccess: true
  }
}

resource blobService 'Microsoft.Storage/storageAccounts/blobServices@2023-01-01' = {
  parent: storage
  name: 'default'
}

resource contenedorDocumentos 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-01-01' = {
  parent: blobService
  name: 'documentos'
  properties: {
    publicAccess: 'Blob'
  }
}

// --------------------------------------------------------------- Key Vault
resource keyVault 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: 'kv-${prefijo}-${take(sufijo, 6)}'
  location: location
  tags: etiquetas
  properties: {
    tenantId: subscription().tenantId
    sku: {
      family: 'A'
      name: 'standard'
    }
    enableRbacAuthorization: false
    enableSoftDelete: true
    softDeleteRetentionInDays: 7
    publicNetworkAccess: 'Enabled'
    accessPolicies: []
  }
}

resource secretoSql 'Microsoft.KeyVault/vaults/secrets@2023-07-01' = {
  parent: keyVault
  name: 'ConnectionStrings--Sql'
  properties: {
    value: 'Server=tcp:${sql.properties.fullyQualifiedDomainName},1433;Database=andesmarket;User Id=andes_admin;Password=${sqlAdminPassword};Encrypt=True'
  }
}

// ---------------------------------------- Application Gateway con WAF v2
resource pipAppGw 'Microsoft.Network/publicIPAddresses@2023-11-01' = {
  name: 'pip-agw-${prefijo}'
  location: location
  tags: etiquetas
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
  }
}

var agwName = 'agw-${prefijo}'
var agwId = resourceId('Microsoft.Network/applicationGateways', agwName)

resource appGw 'Microsoft.Network/applicationGateways@2023-11-01' = {
  name: agwName
  location: location
  tags: etiquetas
  properties: {
    sku: {
      name: 'WAF_v2'
      tier: 'WAF_v2'
      capacity: 1
    }
    gatewayIPConfigurations: [
      {
        name: 'ipconfig'
        properties: {
          subnet: {
            id: vnet.properties.subnets[1].id
          }
        }
      }
    ]
    frontendIPConfigurations: [
      {
        name: 'frontend-publico'
        properties: {
          publicIPAddress: {
            id: pipAppGw.id
          }
        }
      }
    ]
    frontendPorts: [
      {
        name: 'puerto-443'
        properties: {
          port: 443
        }
      }
      {
        name: 'puerto-80'
        properties: {
          port: 80
        }
      }
    ]
    sslCertificates: [
      {
        name: 'cert-tienda'
        properties: {
          data: certificadoPfx
          password: certificadoPassword
        }
      }
    ]
    backendAddressPools: [
      {
        name: 'pool-ingress-aks'
        properties: {
          backendAddresses: [
            {
              ipAddress: ingressIp
            }
          ]
        }
      }
    ]
    backendHttpSettingsCollection: [
      {
        name: 'http-ingress'
        properties: {
          port: 80
          protocol: 'Http'
          cookieBasedAffinity: 'Disabled'
          requestTimeout: 30
        }
      }
    ]
    httpListeners: [
      {
        name: 'listener-https'
        properties: {
          frontendIPConfiguration: {
            id: '${agwId}/frontendIPConfigurations/frontend-publico'
          }
          frontendPort: {
            id: '${agwId}/frontendPorts/puerto-443'
          }
          protocol: 'Https'
          sslCertificate: {
            id: '${agwId}/sslCertificates/cert-tienda'
          }
        }
      }
      {
        name: 'listener-http'
        properties: {
          frontendIPConfiguration: {
            id: '${agwId}/frontendIPConfigurations/frontend-publico'
          }
          frontendPort: {
            id: '${agwId}/frontendPorts/puerto-80'
          }
          protocol: 'Http'
        }
      }
    ]
    requestRoutingRules: [
      {
        name: 'regla-https'
        properties: {
          ruleType: 'Basic'
          priority: 100
          httpListener: {
            id: '${agwId}/httpListeners/listener-https'
          }
          backendAddressPool: {
            id: '${agwId}/backendAddressPools/pool-ingress-aks'
          }
          backendHttpSettings: {
            id: '${agwId}/backendHttpSettingsCollection/http-ingress'
          }
        }
      }
      {
        name: 'regla-http'
        properties: {
          ruleType: 'Basic'
          priority: 200
          httpListener: {
            id: '${agwId}/httpListeners/listener-http'
          }
          backendAddressPool: {
            id: '${agwId}/backendAddressPools/pool-ingress-aks'
          }
          backendHttpSettings: {
            id: '${agwId}/backendHttpSettingsCollection/http-ingress'
          }
        }
      }
    ]
    sslPolicy: {
      policyType: 'Predefined'
      policyName: 'AppGwSslPolicy20150501'
    }
    webApplicationFirewallConfiguration: {
      enabled: true
      firewallMode: 'Detection'
      ruleSetType: 'OWASP'
      ruleSetVersion: '3.2'
    }
  }
}

output aksNombre string = aks.name
output acrServidor string = acr.properties.loginServer
output sqlServidor string = sql.properties.fullyQualifiedDomainName
output appGwIp string = pipAppGw.properties.ipAddress
