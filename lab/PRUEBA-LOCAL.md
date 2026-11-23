# Probar todo el stack en su computador, sin costo en Azure

(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026

Con esta guía, Andes Market, las 8 capas del pipeline, DefectDojo y Kubernetes (kind) corren en su equipo. Lo único
que vive en la nube es la organización de Azure DevOps, y con su plan gratuito no genera cobros.

## 1. Qué necesita Azure y qué no

| Componente | Dónde corre en esta guía | Costo |
|---|---|---|
| Código de Andes Market, SQL Server, Azurite (Storage local) | Docker en su equipo (`docker-compose.yml`) | 0 |
| DefectDojo | Docker en su equipo, puerto 8800 | 0 |
| Agente de Azure Pipelines | Su equipo (en WSL2 si usa Windows) | 0: incluye 1 trabajo paralelo propio con minutos ilimitados |
| Pipeline de seguridad (8 capas) | Lo orquesta Azure DevOps y lo ejecuta su agente | 0 |
| Kubernetes (en lugar de AKS) | kind en Docker, en su equipo | 0 |
| Bicep de Azure (`deploy/infra`) | **No se despliega**: solo lo escanea Checkov | 0 |
| Organización de Azure DevOps, repositorio, pipelines, Boards | dev.azure.com | 0 con hasta 5 usuarios Basic |
| Suscripción de Azure | Solo para iniciar sesión (`az login`): con `crear_vm = false` Terraform no crea nada en ella | 0 |

**Lo que sí cobraría** (y esta guía evita): la VM del laboratorio (`crear_vm = true`, unos USD 25–30 al mes con
apagado diario), trabajos paralelos adicionales (USD 15 al mes cada uno con agente propio) y usuarios Basic
después del quinto (USD 6 por usuario al mes).

### Dos protecciones contra cobros sorpresa

1. **Azure DevOps sin facturación:** en Organization settings → Billing, no configure ninguna suscripción. Sin
   facturación configurada, la organización solo puede usar lo gratuito.
2. **Alerta de presupuesto en Azure** (es gratis): Cost Management → Budgets → presupuesto de USD 5 al mes con aviso
   por correo al 50 %. Si algo se crea por error, se entera el mismo día.

## 2. Requisitos del equipo

- 16 GB de RAM como mínimo (32 GB es más cómodo), 4 núcleos y 60 GB libres en disco.
- **Windows:** Windows 10/11 con WSL2 y Ubuntu 24.04, y Docker Desktop con «Use the WSL 2 based engine» y la
  integración con Ubuntu activada (Settings → Resources → WSL integration). Asigne a WSL al menos 10 GB de memoria.
- **macOS:** Docker Desktop. Con Apple Silicon active «Use Rosetta for x86/amd64 emulation», porque la imagen de SQL
  Server es x86. El agente en macOS se instala a mano (sección 4); se probó menos que Windows y Linux.
- **Linux:** Ubuntu 22.04/24.04 con Docker.
- git, Terraform 1.6 o superior y Azure CLI (en Windows: `winget install Hashicorp.Terraform` y
  `winget install Microsoft.AzureCLI`).

En Windows, haga todo desde la terminal de **Ubuntu (WSL)** con los scripts `.sh`: así el agente, DefectDojo y
Docker comparten `localhost`. Los `.ps1` son la alternativa si prefiere PowerShell.

## 3. Paso a paso

### Paso 0 · Ensayo sin Azure DevOps (30–60 min la primera vez)

Confirma que Docker, las herramientas y Andes Market funcionan antes de tocar la nube.

```bash
git clone <su repo>/andes-market.git && cd andes-market
docker compose up -d --build          # tienda en http://localhost:8080
docker compose down
lab/ensayo-local.sh --sin-dast        # o .\lab\ensayo-local.ps1 -SinDast
```

Deja los reportes en `.resultados-ensayo/`. La primera vez descarga varios GB de imágenes.

### Paso 1 · DefectDojo local (10 min)

```bash
lab/defectdojo/levantar-defectdojo.sh # o .\lab\defectdojo\levantar-defectdojo.ps1
```

Abra http://localhost:8800, entre como admin con la clave que muestra el script y copie la API key v2
(menú de usuario → API v2 Key).

### Paso 2 · Repositorio fuente (5 min)

Suba esta carpeta a un repositorio suyo (GitHub privado o Azure Repos). Terraform lo importa al proyecto. Si es
privado, cree un token de solo lectura.

### Paso 3 · Organización y PAT (10 min)

1. Cree la organización en dev.azure.com (gratis, no pide tarjeta).
2. Cree el **PAT de Terraform** con los alcances de la sección 3 del README del laboratorio y vigencia de pocos días.
3. Cree el **PAT del agente** (solo Agent Pools: Read & manage, vigencia de 1 día).

### Paso 4 · Terraform en modo local (10 min)

```bash
cd lab/terraform
cp terraform.tfvars.local.ejemplo terraform.tfvars   # complete usuario, repo y correo
./laboratorio.sh aplicar                            # o .\laboratorio.ps1 aplicar
```

Con `crear_vm = false` el script pide la API key de DefectDojo en lugar del PAT del agente. Terraform crea en
Azure DevOps el proyecto `andes-demo`: repositorio importado, pipeline `andes-seguridad`, grupo de variables con
la URL y la API key de DefectDojo, environment con aprobación y políticas de rama. **No crea nada en la suscripción
de Azure.** El ejemplo local no agrega miembros, así que no se asigna ninguna licencia.

### Paso 5 · Agente en su equipo (10 min)

Windows, desde PowerShell (el script instala el agente Linux dentro de WSL2):
```powershell
$env:AZP_URL = 'https://dev.azure.com/<organizacion>'
.\lab\agente\instalar-agente.ps1
```
Linux, o desde la terminal de Ubuntu en WSL:
```bash
AZP_URL=https://dev.azure.com/<organizacion> AZP_TOKEN=<PAT del agente> lab/agente/instalar-agente.sh
```
macOS: Organization settings → Agent pools → Andes-Lab → New agent → macOS, y siga las instrucciones (`./config.sh` y
`./run.sh`).

Verifique que el agente aparezca «Online» en el pool **Andes-Lab**.

### Paso 6 · Primera ejecución (40–60 min la primera vez)

Pipelines → andes-seguridad → Run. Mientras corre, el equipo debe quedar encendido y con WSL abierto. Al aprobar
el environment, el stage de despliegue crea un clúster kind efímero y corre `trivy k8s`.

Revise en DefectDojo el producto `andes-demo` con un test por herramienta.

## 4. Plan para la sesión 1 (miércoles)

| Cuándo | Qué hacer |
|---|---|
| Lunes | Pasos 0 a 3 |
| Martes | Pasos 4 a 6. Ejecución completa del pipeline la noche anterior: es la que se muestra en clase |
| Miércoles, antes de clase | Encender Docker y DefectDojo (`docker compose up -d` en la carpeta de DefectDojo), revisar que el agente esté Online |
| Miércoles, 17:50 | Mostrar la ejecución ya terminada: 8 capas, avisos del gate en observación, artefactos y DefectDojo |

Plan B si falla la red o Azure DevOps: los reportes de `.resultados-ensayo/` y DefectDojo local muestran lo mismo.

## 5. Problemas frecuentes en local

| Síntoma | Causa probable |
|---|---|
| El pipeline queda «Waiting for an available agent» | El agente está apagado, WSL se cerró o el equipo entró en suspensión |
| La subida a DefectDojo falla | DefectDojo no está levantado, o el agente no lo ve en `localhost:8800` (en Windows, levante DefectDojo desde Ubuntu/WSL) |
| SQL Server se reinicia | Poca memoria para Docker: suba la memoria de WSL o de Docker Desktop |
| El puerto 8080 está ocupado | Andes Market sigue arriba con compose; `docker compose -p andes down` antes del stage DAST o del port-forward de kind |
| Equipo lento durante el pipeline | Normal en la primera ejecución; desde la segunda, las imágenes ya están en caché |
