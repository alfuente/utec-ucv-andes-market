# Preparación del laboratorio 4 · guía para los equipos

(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026

En el laboratorio de la sesión 4 cada equipo ejecuta un **pipeline de seguridad paralelo** sobre su módulo, sin
tocar el pipeline que ya tiene, o sobre Andes Market si no tiene proyecto. Esta guía parte de lo que normalmente ya
existe en la UCV:

| Debería existir | Para qué |
|---|---|
| La **organización de Azure DevOps de la UCV** y el **proyecto** del módulo, con acceso del equipo | Repos, pipelines, grupos de variables y Boards |
| Un **pool de agentes** con al menos un agente **Linux con Docker** en línea (propio de la UCV o los agentes de Microsoft) | Ejecutar las herramientas del pipeline, que corren como contenedores |
| (Opcional) La URL de un **DefectDojo** alcanzable desde ese agente, y una API key | Ver y gestionar los hallazgos. Sin DefectDojo, el pipeline funciona igual y deja los reportes como artefactos |

Si falta la organización o no hay un agente Linux con Docker, lo que es poco probable, use los **anexos** al final.

> **Advertencia.** Andes Market es una aplicación vulnerable a propósito, con secretos falsos sembrados en el
> código. No la publique ni reutilice esos secretos. El código real de la UCV va solo en la organización de la UCV.

**Tiempo:** de 30 a 45 minutos de preparación, más la primera ejecución del pipeline (de 15 a 60 minutos según las
capas).

---

## Paso 1 · Verificar lo que ya existe (10 min)

1. **Proyecto.** Abra `https://dev.azure.com/<organizacion>/<proyecto>` y confirme que ve *Repos* y *Pipelines*.
2. **Permisos.** En *Pipelines* debe poder usar **New pipeline**, y en *Pipelines → Library*, **+ Variable group**.
   Si no puede, pida al administrador el rol *Contributor* o *Build Administrator* en el proyecto.
3. **Pool y agente.** En *Project settings → Agent pools*, anote el **nombre del pool** que usan los pipelines del
   proyecto y abra la pestaña *Agents*:
   - Debe haber al menos un agente **Online**.
   - En *Capabilities* del agente, `Agent.OS` debe ser **Linux** y debe aparecer **docker**.
   - Si el proyecto usa los agentes de Microsoft (pool *Azure Pipelines*), sirve la imagen `ubuntu-latest`, que ya
     trae Docker.
4. **Prueba rápida (opcional, 3 min).** Cree un pipeline temporal con este YAML en una rama propia, ejecútelo y
   bórrelo después:

   ```yaml
   trigger: none
   pool:
     name: <nombre del pool>        # o: vmImage: ubuntu-latest
   steps:
   - bash: docker version && docker run --rm hello-world
   ```

   Si termina en verde, el agente sirve para el laboratorio.

## Paso 2 · Elegir el camino

| Situación del equipo | Camino | Archivo del pipeline |
|---|---|---|
| Tiene proyecto y pipeline | **A** · pipeline paralelo sobre el repo del módulo | `seguridad-ci/pipeline.yml` |
| Tiene proyecto, pero no pipeline | **B** · primero un pipeline base y después el paralelo | `seguridad-ci/pipeline-base.yml` y `seguridad-ci/pipeline.yml` |
| No tiene proyecto | **C** · Andes Market en el proyecto del curso | `pipelines/seguridad.yml` o `seguridad-ci/ejemplo-andes-market.yml` |

El kit `seguridad-ci/` está en el repositorio público de Andes Market (URL que entrega el docente). Su
`README.md` explica cada archivo.

## Paso 3 · Llevar el código al proyecto (10 min)

**Caminos A y B:**

1. Clone el repositorio de Andes Market en su computador, solo para copiar el kit.
2. En el repo del módulo, cree una rama (`seguridad/pipeline-paralelo`) y copie la carpeta **`seguridad-ci/`** en
   la raíz.
3. En `seguridad-ci/pipeline.yml`, busque **PERSONALICE** y ajuste la solución .NET, las imágenes y la carpeta de
   manifiestos. Las capas de contenedores y Kubernetes se activan en las sesiones 5 y 6.
4. Haga el commit y el PR. El pipeline actual del módulo no cambia: el kit no lo llama ni comparte su trigger.

**Camino C:** en el proyecto que indique el docente, **Repos → Import a repository**, tipo **Git**, con la URL
pública de Andes Market. Póngale el nombre `andes-market-<nombre-del-equipo>` para no chocar con otros equipos.

## Paso 4 · Apuntar el pipeline a su pool (2 min)

En el YAML que va a usar, cambie el bloque `pool` del inicio:

```yaml
pool:
  name: <nombre del pool del paso 1>   # agente propio de la UCV
# o, con los agentes de Microsoft:
pool:
  vmImage: ubuntu-latest
```

En el camino C, el archivo es `pipelines/seguridad.yml` (línea `name: Andes-Lab`).

## Paso 5 · Grupo de variables `defectdojo` (5 min)

1. **Pipelines → Library → + Variable group**, con el nombre **`defectdojo`**, exactamente así. Si el proyecto ya
   tiene uno con ese nombre, úselo y ajuste solo `DD_PRODUCTO`.
2. Variables:

| Nombre | Valor |
|---|---|
| `DD_URL` | La URL de DefectDojo que entregue el docente o el área. **Vacía** si no hay DefectDojo |
| `DD_TOKEN` | La API key de DefectDojo, marcada como secreta con el candado. Vacía si no hay DefectDojo |
| `DD_PRODUCTO` | El nombre del módulo, o `andes-market-<nombre-del-equipo>` en el camino C |
| `GATE_ACTIVO` | `false` |

3. **Save**.

Con un agente de Microsoft, DefectDojo tiene que ser alcanzable desde internet. Si es interno, deje `DD_URL` vacía y
revise los reportes en los artefactos del pipeline.

## Paso 6 · Environment con aprobación (solo camino C, 3 min)

El pipeline completo de Andes Market tiene un stage de despliegue que pide aprobación:

1. **Pipelines → Environments → New environment**, con el nombre **`andes-lab`** y *Resource* **None**.
2. **⋮ → Approvals and checks → + → Approvals**, con los integrantes del equipo como aprobadores.

Los caminos A y B no despliegan nada, así que no necesitan environment.

## Paso 7 · Crear y ejecutar el pipeline (5 min, más la ejecución)

1. **Pipelines → New pipeline → Azure Repos Git** → su repositorio.
2. **Existing Azure Pipelines YAML file** → la rama del paso 3 y el archivo del paso 2 → **Continue**.
3. **Run**. En los caminos A y B, deje marcadas las capas de secretos, SAST y dependencias, y *bloquear* sin marcar.
4. La primera vez aparece *This pipeline needs permission to access resources*: **View → Permit** para el pool, el
   grupo de variables y, en el camino C, el environment.
5. Renombre el pipeline a `<modulo>-seguridad` (o `andes-seguridad-<nombre-del-equipo>`) con **⋮ → Rename/move**.

**Camino B:** antes, cree un pipeline con `seguridad-ci/pipeline-base.yml` y deje que compile y pruebe. Después siga
con el pipeline paralelo.

## Paso 8 · Ver los resultados

- **DefectDojo:** *Products → <DD_PRODUCTO> → Engagements → Pipeline <rama>*. Hay un test por herramienta.
- **Sin DefectDojo:** botón **Artifacts** del resumen de la ejecución. Hay un reporte por capa.
- En el log de cada capa, el paso *Quality gate* dice qué habría bloqueado el gate.

---

## Día a día

| Para… | Haga… |
|---|---|
| Corregir un hallazgo | Rama → corrección → **pull request** → ejecute el pipeline paralelo sobre la rama. Al integrar a `main`, DefectDojo marca como *Mitigated* lo que ya no aparece |
| Validar los PR sin bloquear (sesión 5) | *Repos → Branches → main → Branch policies → Build validation → +*, el pipeline paralelo, *Policy requirement: **Optional*** |
| Activar el quality gate | El parámetro *bloquear* al ejecutar, o `GATE_ACTIVO = true` en el grupo de variables. Solo afecta al pipeline paralelo |
| Agregar una capa | Marque su parámetro al ejecutar o cambie su `default` a `true` (ver `seguridad-ci/README.md`) |

## Problemas frecuentes

| Síntoma | Causa y solución |
|---|---|
| «Could not find a pool with name …» | El nombre del pool del YAML no coincide con el del paso 1, o el pipeline no tiene permiso: *Agent pools → <pool> → Security* |
| «No agent found in pool … which satisfies the demands» o «Waiting for an available agent» | No hay agente Linux en línea en el pool. Avise al administrador o use el anexo B |
| «docker: command not found» | El agente no tiene Docker. Use otro pool, `vmImage: ubuntu-latest` o el anexo B |
| «permission denied … /var/run/docker.sock» | El usuario del agente no está en el grupo `docker` de la máquina. Lo resuelve el administrador del agente |
| «Variable group was not found or is not authorized» | El grupo no se llama exactamente `defectdojo`, o falta el *Permit* del paso 7 |
| «DefectDojo respondió HTTP 000» | El agente no llega a `DD_URL`. Pruebe la URL desde la red del agente o deje `DD_URL` vacía |
| Gitleaks no ve el historial | La capa de secretos necesita historial completo; el kit ya usa `fetchDepth: 0`. Revise que no se haya quitado |
| Una capa tarda demasiado la primera vez | Está descargando imágenes. Las siguientes ejecuciones usan la caché del agente propio. Con agentes de Microsoft, cada ejecución descarga de nuevo |

---

## Anexo A · Si no existe la organización de Azure DevOps

Es poco probable. Solo sirve para el **camino C** (Andes Market): nunca suba código de la UCV a una organización
personal.

1. Entre a https://dev.azure.com con su cuenta Microsoft → **Create new organization**, con un nombre como
   `ucv-devsecops-<nombre-del-equipo>`.
2. Cree un proyecto **privado** `andes-market` e importe el repositorio (paso 3, camino C).
3. Agregue a los demás integrantes del equipo: **Organization settings → Users → Add users**, con nivel *Basic*. Los
   primeros 5 usuarios son gratuitos.
4. No configure facturación. Una organización nueva incluye **un trabajo paralelo con agente propio** y minutos
   ilimitados, pero no siempre trae minutos para los agentes de Microsoft. Por eso, en una organización personal
   use el anexo B para el agente.

## Anexo B · Si no hay un agente Linux con Docker

Es poco probable. Hay dos opciones: un agente en Docker en el computador del equipo (B1) o una VM de la empresa (B2).
Las dos necesitan un pool propio y un PAT:

1. **Pool:** *Organization settings → Agent pools → Add pool* → **Self-hosted**, con el nombre **`Andes-Lab`** y
   **Grant access permission to all pipelines**. Si usa otro nombre, ajuste el YAML (paso 4).
2. **PAT:** icono de usuario → **Personal access tokens → New Token**, con *Expiration* de 7 días y el alcance
   **Agent Pools: Read & manage**, nada más. Cópielo: solo se muestra una vez.

### B1 · Agente y DefectDojo en Docker en su computador

**Requisitos:** 16 GB de RAM, 4 núcleos y 40 GB libres. Docker Desktop con al menos 8 GB de memoria (en Windows,
con el motor WSL 2; en Apple Silicon, con Rosetta activado), o Docker Engine en Linux. En Windows, ejecute los
comandos desde **PowerShell** y no desde WSL. En cada par de comandos, la primera línea es para PowerShell y la
segunda para macOS o Linux.

1. Clone el repositorio de Andes Market y entre en la carpeta.
2. **Imágenes por adelantado** (de 20 a 40 min):
   ```powershell
   .\lab\agente-docker\preparar-imagenes.ps1
   lab/agente-docker/preparar-imagenes.sh
   ```
3. **DefectDojo** (10 min). Al terminar, el script muestra la clave de `admin`. Abra http://localhost:8800 y copie la
   **API v2 Key** desde el menú de usuario:
   ```powershell
   .\lab\defectdojo\levantar-defectdojo.ps1
   lab/defectdojo/levantar-defectdojo.sh
   ```
4. **Agente.** El script pide la URL de la organización y el PAT, y los guarda en `lab/agente-docker/.env`, que no
   se sube al repositorio. Verifique en *Agent pools → Andes-Lab → Agents* que `agente-docker` esté **Online**:
   ```powershell
   .\lab\agente-docker\levantar-agente.ps1
   lab/agente-docker/levantar-agente.sh
   ```
5. En el grupo de variables `defectdojo`, use `DD_URL = http://host.docker.internal:8800`. El agente está dentro de
   un contenedor, y desde ahí su computador se llama `host.docker.internal`.

El agente arranca solo cuando abre Docker. Para detenerlo y desregistrarlo: el mismo script con el argumento
`detener`.

| Síntoma con B1 | Solución |
|---|---|
| El agente no se registra (401, VS30063) | El PAT es de otra organización o le falta *Agent Pools: Read & manage*. Borre `lab/agente-docker/.env` y repita con un PAT nuevo |
| Gitleaks o Semgrep sin resultados, o «no such file or directory» | `/tmp/azp` no se comparte con los contenedores. En Windows, use PowerShell y no WSL. En macOS, agregue `/tmp` en *Settings → Resources → File sharing* |
| SQL Server termina con el código 137 | Falta memoria en Docker Desktop. En Apple Silicon, active Rosetta |
| El despliegue a kind falla con «connection refused 127.0.0.1» | Levante el agente con el script de `lab/agente-docker`, que define las variables que necesita |

### B2 · Agente y DefectDojo en una VM de la empresa

**Tamaño:** Ubuntu Server 22.04 o 24.04, con 4 vCPU, 16 GB de RAM y 100 GB de disco por equipo, o 8 vCPU y 32 GB si
el agente es compartido.

**Red:** sin IP pública. El agente solo sale por HTTPS hacia estos destinos:

| Para | Destinos |
|---|---|
| Agente de Azure Pipelines | `dev.azure.com`, `*.dev.azure.com`, `*.visualstudio.com`, `download.agent.dev.azure.com` |
| Imágenes de las herramientas | `registry-1.docker.io`, `*.docker.io`, `ghcr.io`, `pkg-containers.githubusercontent.com`, `quay.io`, `mcr.microsoft.com` |
| Trivy y Semgrep | `ghcr.io`, `mirror.gcr.io`, `semgrep.dev` |
| Paquetes .NET y binarios | `api.nuget.org`, `download.docker.com`, `kind.sigs.k8s.io`, `dl.k8s.io`, `github.com` |

Con **proxy corporativo**, configúrelo en Docker (`/etc/systemd/system/docker.service.d/http-proxy.conf`) y en el
agente (`./config.sh --proxyurl http://<proxy>:<puerto>`).

**Agente como servicio** (recomendado):

```bash
git clone <URL del repositorio> andes-market && cd andes-market
export AZP_URL=https://dev.azure.com/<organizacion-ucv>
export AZP_TOKEN=<PAT con Agent Pools: Read & manage>
export AZP_POOL=<nombre del pool>
lab/agente/instalar-agente.sh agente-<modulo>
```

Otra opción es usar el agente en Docker de B1 en la VM.

**DefectDojo en la VM:** `lab/defectdojo/levantar-defectdojo.sh`. Después:

- Cambie la clave de `admin`, cree un usuario por persona y use la API key de un usuario de servicio.
- Publíquelo solo hacia la red interna o la VPN, idealmente detrás del proxy inverso de la UCV con HTTPS. En ese
  caso defina `DD_CSRF_TRUSTED_ORIGINS=https://defectdojo.<dominio-interno>` en su `docker-compose`.
- `DD_URL` es `http://localhost:8800` si comparte VM con el agente instalado, o la URL interna si está en otra VM.
- Un DefectDojo sirve a toda el área: un producto por módulo con `DD_PRODUCTO`.
- Si en la VM corre el DAST de Andes Market, mantenga cerrados desde fuera los puertos 8080 a 8096, 1433 y 10000.

## Anexo C · Partir del pipeline completo de Andes Market

Para el módulo se recomienda el kit `seguridad-ci/`. Si un equipo prefiere copiar `pipelines/` de Andes Market,
revise lo siguiente:

- **Rutas:** `src/AndesMarket.sln`, `deploy/k8s`, `deploy/infra` y la lista de servicios del stage de contenedores.
- **Stages:** quite los que no apliquen (contenedores, Kubernetes, IaC) y ajuste `dependsOn`.
- **DAST:** apunte ZAP a un ambiente de prueba sin datos reales, en vez de `docker compose -p andes up`.
- **Despliegue:** reemplace el kind efímero por el despliegue real del módulo y mantenga el environment con
  aprobación.
- **Secretos:** nunca en el repositorio. Van en el grupo de variables como secretos o en Azure Key Vault.
