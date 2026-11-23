# Andes Market · sistema demo del curso DevSecOps (UCV 2026)

Tienda web ficticia en **.NET 8**, con frontend ASP.NET Core MVC, api-gateway YARP, 6 microservicios y Azure SQL,
pensada para correr en **Azure Kubernetes Service**. Es el hilo conductor del curso: se modela en la sesión 2 y
se escanea, corrige y despliega en las siguientes.

> ⚠️ **Contiene fallas de seguridad intencionales.** Úsela solo en su equipo local o en el clúster de laboratorio.
> Nunca la exponga a internet ni use datos reales.

## Empezar por aquí

1. [`docs/descripcion-sistema.md`](docs/descripcion-sistema.md): contexto, componentes, flujos F1–F23 y datos.
2. [`docs/arquitectura/arquitectura-andes-market.drawio`](docs/arquitectura/arquitectura-andes-market.drawio):
   diagrama editable (draw.io o app.diagrams.net). También en PNG y SVG.
3. [`docs/prompts-gemini.md`](docs/prompts-gemini.md): prompts de apoyo para el modelado de amenazas.

## Ejecutar en local

Requisitos: Docker Desktop con al menos 6 GB de RAM.

```bash
docker compose up -d --build
```

| Componente | URL |
|---|---|
| Sitio web | http://localhost:8080 |
| api-gateway | http://localhost:8081 |
| Swagger de identity, catalog, orders, payments, documents, notifications | http://localhost:8091/swagger … http://localhost:8096/swagger |

Usuarios de prueba (ficticios):

| Correo | Clave | Rol |
|---|---|---|
| ana@cliente.pe | Ana2026! | cliente |
| luis@cliente.pe | Luis2026! | cliente |
| rosa@andesmarket.local | Rosa2026! | backoffice |
| admin@andesmarket.local | Admin123! | admin |

Tarjeta de prueba: `4111111111111111` (aprobada) · terminada en `0000` (rechazada).

## Estructura

```
src/Web                    Frontend ASP.NET Core MVC
src/Gateway                api-gateway (YARP)
src/Services/Identity      registro, login, JWT
src/Services/Catalog       productos y reseñas
src/Services/Orders        pedidos
src/Services/Payments      cobros y webhook de la pasarela
src/Services/Documents     adjuntos en Blob Storage
src/Services/Notifications webhooks a clientes
db/init.sql                esquemas y datos sintéticos
deploy/k8s                 manifiestos para AKS
deploy/infra/main.bicep    infraestructura Azure (referencia)
pipelines/seguridad.yml    pipeline de seguridad por capas del docente (8 capas, con despliegue a kind)
seguridad-ci/              kit del pipeline de seguridad paralelo para los módulos (sin tocar su pipeline actual)
pipelines/original/        pipeline original de build y despliegue (inseguro a propósito; solo se lee)
lab/                       laboratorios por sesión, SonarQube, agente, observabilidad, incidente y Terraform del curso
```

## Laboratorio en Azure DevOps

**Equipos del curso:** la preparación del laboratorio con la versión 2 del código (SonarQube, sin DefectDojo) y el
script que deja su repo al día sin cambiar el nombre del pipeline están en
[`lab/LABORATORIO-ALUMNOS.md`](lab/LABORATORIO-ALUMNOS.md). Para llevar las capas al pipeline de su módulo:
[`seguridad-ci/GUIA-CAPAS-EN-SU-PIPELINE.md`](seguridad-ci/GUIA-CAPAS-EN-SU-PIPELINE.md).

Variante con Terraform: ver [`lab/README.md`](lab/README.md): Terraform crea los proyectos de los equipos, el pipeline de seguridad, el
environment con aprobación y las políticas de rama; los scripts instalan el agente propio y SonarQube.
