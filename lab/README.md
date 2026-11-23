# Laboratorio en Azure DevOps como código

> **Equipos del curso:** sigan [`LABORATORIO-ALUMNOS.md`](LABORATORIO-ALUMNOS.md) (versión 2 del código, con
> SonarQube, y `actualizar-repo.ps1` para dejar su repo al día). Esta página es la variante con Terraform para el docente.

(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026

Un `terraform apply` deja listo todo el laboratorio: la VM en Azure con SonarQube y el agente de pipelines ya
instalados, y en Azure DevOps los proyectos de los equipos con el pipeline de seguridad, sus variables, el
ambiente con aprobación y las políticas de rama. Lo único manual es crear dos PAT, completar un archivo de
variables, copiar los tokens de SonarQube a `sonar_tokens` y aceptar el certificado la primera vez.

## 1. Qué queda automático y qué hace usted

| Paso | Quién | Dónde |
|---|---|---|
| Crear la organización de Azure DevOps y subir Andes Market a un repositorio Git suyo | Usted, una vez | dev.azure.com y GitHub/Azure Repos |
| Crear 2 PAT (uno para Terraform, otro de 1 día para registrar el agente) | Usted, una vez | User settings → Personal access tokens |
| Completar `lab/terraform/terraform.tfvars` (equipos, su IP, su clave SSH) | Usted, una vez | Su computador o Azure Cloud Shell |
| `laboratorio.sh aplicar` o `laboratorio.ps1 aplicar` (hacen `terraform apply`) | Usted, un comando | Su computador o Azure Cloud Shell |
| VM Ubuntu en Azure, red con acceso solo desde sus IP, apagado automático diario | **Terraform** | `lab/terraform/vm.tf` |
| Docker, kind, kubectl, SonarQube con HTTPS, un proyecto y un token por equipo | **Terraform (cloud-init en la VM)** | `lab/terraform/vm-cloud-init.yaml.tftpl` |
| Agente de Azure Pipelines registrado en el pool Andes-Lab | **Terraform (cloud-init en la VM)** | mismo archivo |
| Proyectos por equipo, repositorio importado, pipelines, grupo de variables `sonarqube` (URL, proyecto, token y `GATE_ACTIVO`), environment con aprobación, políticas de rama, permisos | **Terraform** | `lab/terraform/azuredevops.tf` |
| Activar los quality gates para todos los equipos (sesión 5) | Usted: `laboratorio.sh gates-on` o `laboratorio.ps1 gates-on` | `terraform.tfvars` (`gate_activo`) |
| Encender la VM antes de cada clase | Usted: `az vm start -g rg-devsecops-lab -n vm-devsecops-lab` | Su equipo o Cloud Shell |
| Borrar todo al terminar el curso | Usted: `laboratorio.sh destruir` o `laboratorio.ps1 destruir` | Su equipo o Cloud Shell |

Sin VM en Azure (máquina del cliente o la suya): `crear_vm = false` y los scripts manuales
`agente/instalar-agente` y `sonarqube/levantar-sonarqube` (ver sección 6).

**Cada script viene en bash (`.sh`) y en PowerShell (`.ps1`)**, con el mismo nombre y el mismo comportamiento:

| Script | bash (Linux, macOS, WSL, Cloud Shell) | PowerShell 7 (Windows, macOS, Linux, Cloud Shell) |
|---|---|---|
| Terraform: verificar, aplicar, gates, salidas, destruir | `lab/terraform/laboratorio.sh` | `lab/terraform/laboratorio.ps1` |
| SonarQube en una máquina propia | `lab/sonarqube/levantar-sonarqube.sh` | `lab/sonarqube/levantar-sonarqube.ps1` |
| Agente propio de Azure Pipelines | `lab/agente/instalar-agente.sh` | `lab/agente/instalar-agente.ps1` (lo instala en WSL2) |
| Ensayo local de las 8 capas | `lab/ensayo-local.sh` | `lab/ensayo-local.ps1` |
| Andes Market en kind (sesión 6) | `deploy/kind/desplegar.sh` | `deploy/kind/desplegar.ps1` |

El pipeline de Azure DevOps sigue usando las versiones bash, porque corre en el agente Linux. En Windows, si la
política bloquea los scripts: `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass`.

## 2. Costo

Una VM en su suscripción de prueba **sí se cobra**, salvo que la cubran créditos (cuenta gratuita nueva de
Azure o créditos mensuales de una suscripción de Visual Studio).

| Concepto | Referencia (East US, pago por uso) | En el curso |
|---|---|---|
| VM Standard_B4as_v2 (4 vCPU, 16 GB) | USD 0,15 por hora encendida (≈ USD 110 al mes si queda prendida 24×7) | 7 sesiones + preparación ≈ 60–80 horas ≈ **USD 10–12** |
| Disco Standard SSD de 128 GB | Se cobra aunque la VM esté apagada | ≈ USD 10 al mes |
| IP pública estática | Se cobra aunque la VM esté apagada | ≈ USD 4 al mes |

Total estimado para el mes del curso: **unos USD 25–30** si la VM se apaga fuera de clase (Terraform la apaga
todos los días a las 23:00, hora de Lima). Confirme el precio de su región en la calculadora de Azure y cree una
alerta de presupuesto en Cost Management. `terraform destroy` al final elimina todo y detiene los cobros.

## 3. Puesta en marcha (unos 30 minutos de su tiempo + 15 minutos de instalación automática)

Lo más simple es trabajar desde **Azure Cloud Shell** (portal de Azure → ícono `>_`), que ya trae Terraform,
la CLI de Azure y Git.

1. **Repositorio fuente.** Suba Andes Market a un repositorio Git suyo (privado). Terraform lo importa en cada proyecto.
2. **PAT para Terraform** (alcance de la organización, no global; los PAT globales dejan de funcionar el
   1 de diciembre de 2026), vigencia de pocos días, con: Project and Team (read, write & manage), Code (read & write),
   Build (read & execute), Variable Groups (read, create & manage), Agent Pools (read & manage),
   Environment (read & manage), Member Entitlement Management (read & write), Graph (read & manage).
3. **PAT para el agente:** solo Agent Pools (read & manage), vigencia de 1 día. El agente lo usa para registrarse y
   después no lo necesita.
4. **Clave SSH:** `ssh-keygen -t ed25519` y copie el contenido de `~/.ssh/id_ed25519.pub`.
5. **Variables:** la primera ejecución de `verificar` crea `terraform.tfvars` desde el ejemplo; complételo
   (equipos, aprobador, su IP en `ips_permitidas`, clave SSH) y vuelva a ejecutarlo. El script revisa
   herramientas, inicia sesión en Azure, toma la suscripción y **pide los PAT sin mostrarlos** si no están
   definidos como variables de entorno.

   bash:
   ```bash
   cd lab/terraform
   ./laboratorio.sh verificar
   ```
   PowerShell:
   ```powershell
   cd lab\terraform
   .\laboratorio.ps1 verificar
   ```
   Si prefiere definir los secretos antes (por ejemplo, para no escribirlos en cada ejecución):

   | Variable | bash | PowerShell |
   |---|---|---|
   | Organización | `export AZDO_ORG_SERVICE_URL=https://dev.azure.com/<org>` | `$env:AZDO_ORG_SERVICE_URL = 'https://dev.azure.com/<org>'` |
   | PAT de Terraform | `export AZDO_PERSONAL_ACCESS_TOKEN=<PAT>` | `$env:AZDO_PERSONAL_ACCESS_TOKEN = '<PAT>'` |
   | PAT del agente | `export TF_VAR_agente_pat=<PAT>` | `$env:TF_VAR_agente_pat = '<PAT>'` |
   | Token del repo fuente | `export TF_VAR_repo_fuente_token=<token>` | `$env:TF_VAR_repo_fuente_token = '<token>'` |
   | Suscripción | `export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)` | `$env:ARM_SUBSCRIPTION_ID = az account show --query id -o tsv` |

6. **Aplicar:** `./laboratorio.sh aplicar` o `.\laboratorio.ps1 aplicar` (hace `terraform init` y `terraform apply`).
   Al terminar muestra la URL de SonarQube, el comando SSH y dónde quedan los tokens.
7. **Esperar la instalación** (unos 15 minutos): `ssh azureuser@<ip>` y `sudo tail -f /var/log/lab-instalacion.log`.
   Termina cuando aparece `/opt/lab/RESUMEN.txt` y el agente figura «Online» en Organization settings → Agent pools.
8. **Tokens de SonarQube:** `ssh azureuser@<ip> sudo cat /opt/lab/sonarqube-tokens.txt`. Copie cada token a
   `sonar_tokens` (por ejemplo `$env:TF_VAR_sonar_tokens = '{"andes-demo"="sqp_..."}'`) y vuelva a aplicar.
   SonarQube abre en `https://<ip>`: el navegador avisa que el certificado no es público (lo emite la CA interna
   de Caddy); acéptelo. La clave de admin está en `/opt/sonarqube/.credenciales`.
9. **Primera ejecución:** Pipelines → andes-seguridad → Run. Opcional: instale la extensión «SARIF SAST Scans
   Tab» (Microsoft DevLabs) para ver los hallazgos de Semgrep en una pestaña del pipeline.

## 4. Qué muestra la primera ejecución sobre Andes Market

Andes Market está sembrado para que cada capa encuentre algo. Valores aproximados de una ejecución completa
(dependen de la versión de cada herramienta y de sus bases de vulnerabilidades):

| Capa | Herramienta | Qué debería aparecer |
|---|---|---|
| 1 · Secretos | Gitleaks | Unos 9 hallazgos: clave JWT en los `appsettings.json` y el ConfigMap, API key de la pasarela, clave de Storage. La clave de ACR del pipeline **no** aparece porque su nombre (`acrClave`) no coincide con las reglas por defecto: buen punto para hablar de reglas propias. |
| 2 · SAST | Semgrep | Unos 15–25: inyección SQL, SSRF, redirección abierta, `Html.Raw`, deserialización con `TypeNameHandling.All`, validación de certificado deshabilitada, JWT sin validar vigencia, página de excepciones de desarrollo, formularios sin antiforgery. Varios son de severidad ERROR (bloquean). |
| 3 · Dependencias | Trivy | `Newtonsoft.Json` 12.0.3 y `System.Data.SqlClient` 4.8.5, con severidad alta y versión corregida (bloquean). SBOM CycloneDX como artefacto. |
| 4 · Contenedores | Hadolint + Trivy | Hadolint: `apt-get` sin versiones fijadas en web y notifications. Trivy config: imágenes que corren como root y sin HEALTHCHECK. Trivy image: vulnerabilidades del sistema base de las 8 imágenes. |
| 5 · Kubernetes | Trivy + Kubescape | La capa más rica: contenedores privilegiados y como root, acceso al host, RBAC excesivo, secretos en texto plano, imágenes `:latest`, sin límites de recursos, servicio expuesto con IP pública, ausencia de NetworkPolicy. Muchos son altos o críticos. |
| 6 · IaC (introducción) | Checkov | Decenas de malas configuraciones en el Bicep de referencia (Storage y SQL públicos, TLS 1.0, WAF en Detección, ACR con usuario admin) y en el pipeline original. Informativo, sin gate. |
| 7 · DAST | ZAP baseline | Encabezados de seguridad ausentes, cookies sin flags, Swagger y páginas de error expuestas. Pocos o ningún riesgo alto (ZAP baseline no ataca). |

Los reportes de cada capa quedan como artefacto de la ejecución. Con el kit `seguridad-ci`, además, todos llegan a
SonarQube como issues externos del proyecto del equipo, y su pestaña *Activity* muestra la evolución.

## 5. Quality gates: cuándo se rompe el pipeline

Cada capa evalúa sus hallazgos críticos y altos con `pipelines/scripts/gate.py`:

| Capa | Bloquea si hay |
|---|---|
| Secretos | cualquier secreto detectado |
| SAST | hallazgos de severidad ERROR |
| Dependencias e imágenes | vulnerabilidades HIGH o CRITICAL **con versión corregida disponible** |
| Dockerfiles y Kubernetes | configuraciones inseguras HIGH o CRITICAL (Trivy) |
| DAST | alertas de riesgo alto |
| IaC (introducción) | no bloquea |

| Momento del curso | Estado del gate | Qué se ve |
|---|---|---|
| Sesiones 1 a 4 | **En observación** | El pipeline pasa y cada capa avisa «con el gate activo habría detenido el pipeline (N hallazgos)». |
| Sesión 3 (capa de código) | Demo puntual | El docente ejecuta Andes Market con `bloquear = true`: el pipeline se rompe en la primera capa. |
| Sesión 5 en adelante | **Activo para todos** | `laboratorio.sh gates-on` o `laboratorio.ps1 gates-on` (cambia `gate_activo = true` y aplica). Críticos y altos rompen el pipeline y, por la política de rama, un PR con críticos o altos ya no se integra a main. |

Excepciones (para lo que no se puede corregir antes del cierre): se registran en la herramienta con fecha y
responsable y en la planilla de amenazas como riesgo aceptado: `.gitleaksignore`, comentario
`// nosemgrep: <regla> - motivo, responsable, fecha`, `.trivyignore` con `exp:AAAA-MM-DD`. Si una herramienta no
genera su reporte, con el gate activo el paso falla: sin evidencia no se asume que está todo bien.

## 6. Sin VM en Azure

**Para probar todo en su computador sin costo en Azure, siga [PRUEBA-LOCAL.md](PRUEBA-LOCAL.md)** (modo local con
`terraform.tfvars.local.ejemplo`).

En una máquina Ubuntu propia o del cliente (4 vCPU, 16 GB, 100 GB, Docker):

bash (Ubuntu):
```bash
lab/sonarqube/levantar-sonarqube.sh <proyecto>   # SonarQube en el puerto 9000
AZP_URL=https://dev.azure.com/<org> AZP_TOKEN=<PAT del agente> lab/agente/instalar-agente.sh
```
PowerShell (Windows con Docker Desktop y WSL2):
```powershell
.\lab\sonarqube\levantar-sonarqube.ps1 <proyecto> # SonarQube en el puerto 9000, sobre Docker Desktop
$env:AZP_URL = 'https://dev.azure.com/<org>'
.\lab\agente\instalar-agente.ps1                 # pide el PAT; instala el agente Linux dentro de WSL2
```
El agente va en WSL2 y no como agente Windows nativo porque el pipeline usa pasos bash e imágenes Docker de Linux.

Luego Terraform con `crear_vm = false`, `sonar_url` y `TF_VAR_sonar_tokens` (los tokens que entregó el script).

## 7. Cómo mostrarlo en clase

| Momento | Qué mostrar |
|---|---|
| Sesión 1 | Una ejecución ya terminada: las 8 capas, sus avisos de gate y sus reportes. |
| Sesión 3 | Gitleaks contradice «Key Vault para secretos»; un PR que corrige un finding pasa por revisor y pipeline; el gate con `bloquear = true`. |
| Sesión 4 | Qué detectó cada capa y qué no, cruzado con el modelo de amenazas. |
| Sesión 5 | Contenedores y Kubernetes: imagen endurecida, Kubescape sobre kind y Pod Security; resultados centralizados en SonarQube (`lab/LABORATORIO-SESION-5.md`). |
| Sesión 6 | Introducción a IaC: Andes Market con Terraform sobre Docker, plan, drift y estado (`lab/LABORATORIO-SESION-6.md`). |
| Sesión 7 | Seguridad en IaC: Checkov y SonarQube, política propia y gate del PR (`lab/LABORATORIO-SESION-7.md`). |
| Sesión 8 | Observabilidad: Loki, Alloy, Prometheus y Grafana con un ataque simulado (`lab/observabilidad/`, `lab/LABORATORIO-SESION-8.md`). |
| Sesión 9 | Respuesta ante incidentes: PAT filtrado y dependencia maliciosa (`lab/incidente/`, `lab/LABORATORIO-SESION-9.md`). |
| Sesión 10 | Taller final: demo del pipeline de cada participante (`lab/LABORATORIO-SESION-10.md`). |

Consejo: ejecute el pipeline de demo la noche anterior y muestre esa ejecución; en vivo, solo lo corto. Si la red
falla, `lab/ensayo-local.sh` o `lab\ensayo-local.ps1` genera los mismos reportes en su equipo (`GATE=1` o
`$env:GATE = '1'` muestra qué bloquearía).

## 8. Problemas frecuentes

| Síntoma | Causa probable |
|---|---|
| El agente no aparece en el pool | La instalación sigue corriendo (vea el log) o el PAT del agente venció antes de que arrancara la VM. |
| «No hosted parallelism has been purchased or granted» | El pipeline quedó apuntando a agentes de Microsoft: use el pool Andes-Lab (es el que fija `pipelines/seguridad.yml`). |
| El pipeline queda «Queued» mucho tiempo | Un solo trabajo paralelo por organización: otro equipo está ejecutando. |
| SonarQube no abre | La VM está apagada (`az vm start`) o su IP actual no está en `ips_permitidas`. |
| El stage de SonarQube dice «Sin SONAR_URL o SONAR_TOKEN» | Falta copiar el token del equipo a `sonar_tokens` y volver a aplicar. |
| Terraform falla en `azuredevops_group_membership` | En organizaciones en español el grupo puede llamarse distinto: ajuste `grupo_colaboradores`. |
