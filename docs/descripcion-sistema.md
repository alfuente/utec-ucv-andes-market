# Andes Market · descripción del sistema para el modelado de amenazas

> **Sistema sintético de laboratorio.** Andes Market es una empresa ficticia. El sistema contiene fallas de seguridad
> intencionales: úselo solo en su equipo local o en el clúster de laboratorio del curso.

## 1. Contexto de negocio

Andes Market vende productos peruanos por internet a personas y a empresas. El área de TI mantiene una tienda web
construida en .NET 8 y desplegada en **Azure Kubernetes Service (AKS)**. El sistema:

- muestra el catálogo y permite publicar reseñas;
- registra pedidos y cobra con tarjeta a través de una **pasarela de pagos externa**;
- permite adjuntar documentos a un pedido (comprobantes, guías, reclamos) y descargar facturas;
- avisa el estado de los pedidos a los sistemas de clientes empresa mediante **webhooks**;
- ofrece un **backoffice** para que los empleados vean todos los pedidos y ajusten precios.

Volumen esperado: unos 3 000 pedidos diarios; temporadas altas en Fiestas Patrias y diciembre.

## 2. Diagrama de arquitectura

![Arquitectura de Andes Market](arquitectura/arquitectura-andes-market.png)

Archivo editable: [`arquitectura/arquitectura-andes-market.drawio`](arquitectura/arquitectura-andes-market.drawio)
(se abre en [app.diagrams.net](https://app.diagrams.net) o en draw.io Desktop). Los flujos están numerados F1 a F23
y se describen en la sección 5.

## 3. Actores

| Actor | Descripción | Acceso |
|---|---|---|
| Cliente | Persona o empresa que compra en la tienda | Internet → Application Gateway |
| Empleado backoffice | Personal de Andes Market con rol `backoffice` o `admin` | Internet → Application Gateway (misma URL que los clientes) |
| Pasarela de pagos | Proveedor externo que procesa tarjetas y confirma cobros por webhook | Recibe llamadas de payments-svc y llama al webhook público |
| Sistemas de clientes empresa | Reciben eventos de pedidos en una URL que ellos registran | Llamados por notifications-svc |
| Equipo de TI / pipeline | Construye y despliega desde Azure DevOps | ACR y AKS |

## 4. Componentes

| Capa | Componente | Tecnología | Responsabilidad | Datos que maneja |
|---|---|---|---|---|
| Borde | Application Gateway | Azure Application Gateway WAF v2 | Termina TLS, WAF, reenvía al ingress | Todo el tráfico de entrada |
| Borde | Ingress NGINX | NGINX Ingress Controller (LB interno) | Enruta `/api` → api-gateway y `/` → web | Todo el tráfico de entrada |
| Presentación | web | ASP.NET Core MVC (.NET 8) | Páginas del sitio; guarda el JWT del usuario en cookie | Credenciales (en tránsito), datos de tarjeta (en tránsito), datos personales |
| Lógica | api-gateway | YARP (.NET 8) | Enruta `/api/{servicio}/...` al microservicio | Todo el tráfico de API |
| Lógica | identity-svc | Minimal API .NET 8 | Registro, login, emisión de JWT, recuperación de clave | Credenciales, datos personales |
| Lógica | catalog-svc | Minimal API .NET 8 | Productos, búsqueda, reseñas, cambio de precios | Catálogo, reseñas |
| Lógica | orders-svc | Minimal API .NET 8 | Pedidos; llama a payments y a notifications | Pedidos, direcciones, datos de tarjeta (en tránsito) |
| Lógica | payments-svc | Minimal API .NET 8 | Cobro con la pasarela, webhook de resultado, consulta de pagos | **Datos de tarjeta** |
| Lógica | documents-svc | Minimal API .NET 8 | Subida y descarga de documentos | Documentos de clientes |
| Lógica | notifications-svc | Minimal API .NET 8 | Registro de webhooks, prueba de URL, reenvío de eventos | URLs de clientes, eventos de pedidos |
| Datos | Azure SQL Database | Base `andesmarket`, un esquema por servicio | Persistencia de todos los servicios | Todo lo anterior |
| Datos | Storage Account | Blob, contenedor `documentos` | Archivos adjuntos | Documentos de clientes |
| Plataforma | Key Vault | Azure Key Vault + Secrets Store CSI Driver | Secretos de la aplicación | Cadena de conexión SQL |
| Plataforma | Container Registry | Azure Container Registry | Imágenes de los 8 componentes | Imágenes |
| CI/CD | Azure DevOps | Repos + Pipelines | Build, push a ACR y despliegue en AKS | Código, credenciales de despliegue |

## 5. Flujos de datos

| Flujo | Origen → destino | Protocolo | Qué viaja | Autenticación |
|---|---|---|---|---|
| F1 | Cliente → Application Gateway | HTTPS 443 | Navegación, login, pedidos con datos de tarjeta, archivos | Cookie con JWT (después del login) |
| F2 | Empleado → Application Gateway | HTTPS 443 | Backoffice: pedidos de todos los clientes, cambio de precios | Cookie con JWT con rol |
| F3 | Application Gateway → Ingress NGINX | HTTP 80 | Todo el tráfico de F1, F2 y F16 | Ninguna (red interna) |
| F4 | Ingress → web | HTTP 8080 | Páginas y formularios | Cookie |
| F5 | Ingress → api-gateway | HTTP 8080 | Llamadas directas a `/api/...` (incluye el webhook de la pasarela) | Según el servicio |
| F6 | web → api-gateway | HTTP 8080 | Llamadas de la web a las APIs | `Authorization: Bearer <JWT>`; encabezado `X-Rol` en backoffice |
| F7 | api-gateway → identity-svc | HTTP 8080 | Login, registro, recuperación de clave | Ninguna (son endpoints públicos) |
| F8 | api-gateway → catalog-svc | HTTP 8080 | Búsqueda, reseñas, cambio de precios | JWT para escribir |
| F9 | api-gateway → orders-svc | HTTP 8080 | Crear y consultar pedidos; backoffice | JWT; `X-Rol` en backoffice |
| F10 | api-gateway → payments-svc | HTTP 8080 | Webhook de resultado de la pasarela | Ninguna |
| F11 | api-gateway → documents-svc | HTTP 8080 | Subida y descarga de archivos | JWT |
| F12 | api-gateway → notifications-svc | HTTP 8080 | Registro y prueba de webhooks | JWT |
| F13 | orders-svc → payments-svc | HTTP 8080 | Número de tarjeta, CVV, monto | Ninguna (llamada interna) |
| F14 | orders-svc → notifications-svc | HTTP 8080 | Evento `PedidoCreado` en JSON | Ninguna (llamada interna) |
| F15 | payments-svc → pasarela de pagos | HTTPS 443 | Tarjeta, CVV, monto | API key en encabezado `X-Api-Key` |
| F16 | Pasarela → Application Gateway (→ F3 → F5 → F10) | HTTPS 443 | Resultado del cobro (referencia, estado, firma) | Campo `firma` en el cuerpo |
| F17 | notifications-svc → sistemas de clientes | HTTP o HTTPS saliente | Evento del pedido | Ninguna |
| F18 | documents-svc → Storage Account | HTTPS | Archivos | Clave de la cuenta de almacenamiento |
| F19 | 6 microservicios → Azure SQL | TDS 1433 | Lectura y escritura de todos los esquemas | Un único login SQL compartido |
| F20 | AKS (orders-svc) → Key Vault | HTTPS | Cadena de conexión SQL | Identidad administrada del kubelet |
| F21 | AKS → Container Registry | HTTPS | Descarga de imágenes | Identidad del clúster |
| F22 | Azure DevOps → Container Registry | HTTPS | Publicación de imágenes | Usuario y clave de ACR |
| F23 | Azure DevOps → AKS | HTTPS (API de Kubernetes) | `kubectl apply` de los manifiestos | Service connection con kubeconfig de administrador |

## 6. Datos y su clasificación

| Dato | Clasificación | Dónde se guarda |
|---|---|---|
| Credenciales de usuarios (hash de clave, código de recuperación) | Confidencial | `seg.Usuarios` |
| Nombre, correo, dirección de envío | Dato personal (Ley 29733) | `seg.Usuarios`, `ped.Pedidos` |
| Número de tarjeta y CVV | Datos de tarjeta (PCI DSS) | `pag.Pagos` |
| Documentos adjuntos | Confidencial / puede contener datos personales | Contenedor `documentos` |
| URLs de webhook de clientes | Interna | `ntf.Suscripciones` |
| Catálogo y reseñas | Pública | `cat.*` |
| Secretos: clave JWT, API key de la pasarela, cadenas de conexión, clave de ACR | Secreto | `appsettings.json`, ConfigMap, Key Vault, pipeline |

## 7. Controles de seguridad que el equipo declara tener hoy

- TLS en el borde con Application Gateway y WAF.
- Autenticación con JWT en los endpoints que escriben datos.
- Consultas SQL parametrizadas.
- Azure Key Vault para secretos.
- AKS con RBAC de Kubernetes habilitado.
- Imágenes construidas por el pipeline y publicadas en un registro privado (ACR).
- Un esquema de base de datos por microservicio.
- Build de contenedores multi-etapa y health checks en los pods.

> Parte del ejercicio es verificar si estos controles existen de verdad, si cubren todos los flujos y qué falta.

## 8. Repositorio

| Carpeta | Contenido |
|---|---|
| `src/Web` | Frontend ASP.NET Core MVC |
| `src/Gateway` | api-gateway (YARP) |
| `src/Services/*` | Los 6 microservicios |
| `db/init.sql` | Esquemas y datos sintéticos |
| `deploy/k8s` | Manifiestos de AKS |
| `deploy/infra/main.bicep` | Infraestructura Azure |
| `pipelines/original/azure-pipelines.yml` | Pipeline de build y despliegue (el original del equipo, inseguro) |
| `docker-compose.yml` | Ambiente local completo |
