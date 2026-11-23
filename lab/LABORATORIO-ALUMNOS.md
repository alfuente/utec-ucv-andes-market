# Preparación del laboratorio · versión 2 del código · guía para los equipos

(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026

Desde la sesión 5 el código del curso está en su **versión 2**: los resultados de todas las herramientas se revisan
en **SonarQube** y **DefectDojo ya no se usa**. Esta guía deja su repositorio y su pipeline en esa versión, partiendo
de cero, sin mezclar archivos viejos y nuevos.

| Cambia | No cambia |
|---|---|
| El grupo de variables pasa a llamarse **`sonarqube`** (con `GATE_ACTIVO` adentro) | El **nombre del pipeline** y el archivo YAML al que apunta |
| SonarQube en `http://localhost:9000` reemplaza a DefectDojo | Las capas, las herramientas y sus versiones |
| Se agregan la capa de IaC (Checkov) y el stage *Resultados en SonarQube* | El pool, el agente y el environment `andes-lab` |
| Se borran `lab\defectdojo\` y los scripts `subir-defectdojo` | El código de Andes Market (`src\`) |

Todo se hace en **Windows, con PowerShell** y Docker Desktop abierto.

> **Advertencia.** Andes Market es una aplicación vulnerable a propósito, con secretos falsos sembrados en el
> código. No la publique ni reutilice esos secretos. El código real de la UCV va solo en la organización de la UCV.

**Tiempo:** de 30 a 45 minutos, más la primera ejecución del pipeline.

---

## Paso 0 · Descargar la versión 2 (5 min)

1. Descargue **`Andes_Market_repo_completo.zip`** de la carpeta del curso.
2. Descomprímalo en una carpeta **fuera** de su repositorio, por ejemplo `C:\curso\andes-market-v2`.
3. Abra PowerShell en esa carpeta y desbloquee los scripts (Windows marca como «descargados de internet» los
   archivos de un zip):

   ```powershell
   cd C:\curso\andes-market-v2
   Get-ChildItem -Recurse -File | Unblock-File
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
   ```

La carpeta debe tener `seguridad-ci\capas\sonarqube.yml` y **no** debe tener `lab\defectdojo\`.

## Paso 1 · Verificar lo que ya existe (5 min)

1. **Proyecto.** Abra `https://dev.azure.com/<organizacion>/<proyecto>` y confirme que ve *Repos* y *Pipelines*.
   Necesita poder usar **New pipeline** y, en *Pipelines → Library*, **+ Variable group**.
2. **Agente.** En *Project settings → Agent pools → <su pool> → Agents* debe haber un agente **Online**, con
   `Agent.OS` = **Linux** y **docker** en *Capabilities*. Si usa el agente en Docker de su computador
   (`lab\agente-docker`), abra Docker Desktop y espere a que aparezca Online. Si no tiene agente, vea el anexo B.
3. **git.** `git --version` en PowerShell. Si no lo tiene: `winget install Git.Git` y abra otra ventana.

## Paso 2 · Ubicar su caso

| Su situación | Qué hace el paso 3 | Modo del script |
|---|---|---|
| **Andes Market** (ya tiene el repo `andes-market-<equipo>` en Azure Repos) | Deja el repo **igual al zip**, desde cero | `completo` (recomendado) |
| Andes Market, y quiere conservar sus correcciones en `src\` | Reemplaza solo lo del curso: `seguridad-ci\`, `pipelines\`, `lab\`, `iac\` y `deploy\kind\` | `curso` |
| **Su módulo** (ya tiene `seguridad-ci\` en el repo del módulo) | Reemplaza solo la carpeta `seguridad-ci\` | `kit` |
| Todavía no tiene repo en Azure Repos | Crea el repo y sube el zip | Vea el paso 3B |

## Paso 3 · Llevar la versión 2 a su repo (10 min)

### 3A · Ya tiene repo

1. **Clone su repo** de Azure Repos (*Repos → Clone → copiar la URL HTTPS*) en una carpeta nueva. Si ya lo tenía
   clonado, use esa carpeta y antes ejecute `git checkout main` y `git pull`.

   ```powershell
   git clone https://dev.azure.com/<organizacion>/<proyecto>/_git/<su-repo> C:\curso\mi-repo
   ```

2. **Ejecute el script** desde la carpeta del zip, con el modo del paso 2:

   ```powershell
   cd C:\curso\andes-market-v2
   .\lab\actualizar-repo.ps1 -Destino C:\curso\mi-repo -Modo completo
   ```

   El script crea la rama `curso/version-2`, copia los archivos y hace el commit. **No** borra sus archivos
   locales (`lab\agente-docker\.env`, `lab\sonarqube\.credenciales`, `terraform.tfvars`) y **conserva el pool**
   que tenían sus YAML. Su carpeta `seguridad-ci` anterior queda respaldada al lado del repo.

3. **Solo en el modo `kit`:** el script muestra los valores **PERSONALICE** que tenía antes (reglas de Semgrep,
   solución, imágenes, manifiestos). Vuelva a ponerlos en `seguridad-ci\pipeline.yml` y haga otro commit. La
   guía `seguridad-ci\GUIA-CAPAS-EN-SU-PIPELINE.md` explica cada valor.

4. **Suba la rama y complete el PR:**

   ```powershell
   cd C:\curso\mi-repo
   git push -u origin curso/version-2
   ```

   En Azure Repos: *Pull requests → New pull request* → `curso/version-2` hacia `main` → **Create** →
   **Complete**. Si `main` tiene la validación del pipeline como política, espere a que termine o márquela como
   opcional.

**¿Por qué el pipeline conserva su nombre?** El pipeline de Azure DevOps apunta a un repo y a un archivo YAML
(`/seguridad-ci/ejemplo-andes-market.yml` o `/seguridad-ci/pipeline.yml`). El script
cambia el contenido de esos archivos, no su ruta, así que no hay que crear ni renombrar nada.

### 3B · Todavía no tiene repo

1. *Repos → (lista de repos) → New repository* → nombre `andes-market-<equipo>` → **sin** README → *Create*.
2. Desde la carpeta del zip:

   ```powershell
   cd C:\curso\andes-market-v2
   git init -b main
   git add .
   git commit -m "Andes Market · versión 2 del curso"
   git remote add origin https://dev.azure.com/<organizacion>/<proyecto>/_git/andes-market-<equipo>
   git push -u origin main
   ```

3. En el paso 6, cree el pipeline.

## Paso 4 · SonarQube y grupo de variables `sonarqube` (15 min, más la descarga)

1. **Levante SonarQube** en su computador (si el docente le entregó un SonarQube compartido, sáltese este punto):

   ```powershell
   cd C:\curso\mi-repo
   .\lab\sonarqube\levantar-sonarqube.ps1                # proyecto andes-market
   .\lab\sonarqube\levantar-sonarqube.ps1 mi-modulo      # o el nombre de su módulo
   ```

   Abre `http://localhost:9000`, crea el proyecto con el quality gate **Andes-Seguridad** y muestra un **token**
   que solo sirve para ese proyecto. La clave de `admin` queda en `lab\sonarqube\.credenciales`.

2. *Pipelines → Library → + Variable group* → nombre **`sonarqube`**, exactamente así:

   | Variable | Valor |
   |---|---|
   | `SONAR_URL` | `http://host.docker.internal:9000` con el agente en Docker de su computador · `http://localhost:9000` con el agente instalado en el mismo equipo · la URL del docente con un SonarQube compartido |
   | `SONAR_PROYECTO` | `andes-market` o el nombre de su módulo (el mismo del punto 1) |
   | `SONAR_TOKEN` | El token del punto 1, **marcado como secreto** (candado) |
   | `GATE_ACTIVO` | `false` |

   **Save**.

3. Si usa el agente en Docker de su computador, recréelo para que tome la configuración nueva:

   ```powershell
   docker compose -f lab\agente-docker\docker-compose.yml up -d
   ```

4. **Limpieza de la versión anterior.** Cuando la primera ejecución termine bien (paso 6):
   - *Pipelines → Library →* grupo **`defectdojo`** *→ Delete*.
   - Si levantó DefectDojo en su computador, apáguelo para liberar memoria:
     `docker compose -p defectdojo down -v`. La carpeta `defectdojo` de su perfil de usuario se puede borrar.

## Paso 5 · Environment con aprobación (solo Andes Market, 3 min)

Si ya existe `andes-lab` en *Pipelines → Environments*, no haga nada. Si no:

1. *Pipelines → Environments → New environment* → nombre **`andes-lab`** → *Resource:* **None**.
2. *⋮ → Approvals and checks → + → Approvals*, con los integrantes del equipo como aprobadores.

## Paso 6 · Ejecutar el pipeline (5 min, más la ejecución)

**Si el pipeline ya existe:** *Pipelines →* su pipeline *→ Run pipeline*. Antes de completar el PR puede elegir la
rama `curso/version-2` en *Branch/tag*; después, `main`.

En Andes Market, el pipeline del laboratorio usa **`/seguridad-ci/ejemplo-andes-market.yml`**, que es el que envía
los resultados a SonarQube. Si el suyo apunta a `/pipelines/seguridad.yml` (el pipeline completo del docente),
cámbielo sin perder el nombre: *Edit → ⋮ → Settings → YAML file path* → `/seguridad-ci/ejemplo-andes-market.yml` →
**Save**.

**Si es nuevo:**

1. *Pipelines → New pipeline → Azure Repos Git →* su repo *→ Existing Azure Pipelines YAML file*.
2. *Branch:* `main` · *Path:*

   | Caso | Archivo |
   |---|---|
   | Andes Market | `/seguridad-ci/ejemplo-andes-market.yml` (el mismo kit que se usa en su módulo) |
   | Su módulo | `/seguridad-ci/pipeline.yml` |

3. *Continue →* menú junto a *Run →* **Save**, y *⋮ → Rename/move* con el nombre de siempre:
   **`andes-seguridad-<equipo>`** para Andes Market o **`<modulo>-seguridad`** para su módulo.
4. **Run pipeline**: deje marcadas las capas de la sesión y *Activar el quality gate* sin marcar.

La primera vez aparece *This pipeline needs permission to access resources*: **View → Permit** para el pool, el grupo
`sonarqube` y, en Andes Market, el environment.

## Paso 7 · Ver los resultados

| Dónde | Qué mira |
|---|---|
| SonarQube → su proyecto | Los issues propios de SonarQube y los de las demás herramientas (*external*), en un solo lugar, y el quality gate |
| Cada stage → paso *Quality gate · …* | Cuántos hallazgos críticos o altos habrían detenido el pipeline |
| *Artifacts* de la ejecución | Los reportes originales de cada herramienta, el SBOM y los SARIF |

Si SonarQube no está disponible, el pipeline termina igual y los reportes quedan en los artefactos.

---

## Día a día

| Para… | Haga… |
|---|---|
| Corregir un hallazgo | Rama → corrección → **pull request** → ejecute el pipeline sobre la rama. Al integrar a `main`, SonarQube muestra el issue como cerrado en el siguiente análisis |
| Validar los PR sin bloquear | *Repos → Branches → main → Branch policies → Build validation → +*, el pipeline de seguridad, *Policy requirement:* **Optional** |
| Activar el quality gate | El parámetro *Activar el quality gate* al ejecutar, o `GATE_ACTIVO = true` en el grupo `sonarqube` |
| Agregar una capa | Marque su parámetro al ejecutar o cambie su `default` a `true` (ver `seguridad-ci\README.md`) |
| Llevar las capas a su módulo | `seguridad-ci\GUIA-CAPAS-EN-SU-PIPELINE.md` |

## Problemas frecuentes

| Síntoma | Causa y solución |
|---|---|
| «… no se puede cargar porque la ejecución de scripts está deshabilitada» | `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass` en esa ventana, y `Unblock-File` del paso 0 |
| El script dice «Su repo tiene cambios sin commit» | Haga commit de lo suyo (`git add -A; git commit -m "..."`) o descártelo (`git restore .`) y repita |
| El script dice «La rama curso/version-2 ya existe» | Ya lo ejecutó antes. `git branch -D curso/version-2` en su repo, o use `-Rama curso/version-2b` |
| «Could not find …/seguridad-ci/comun/preparar.yml» | Al repo le faltan archivos. Ejecute el paso 3 con `-Modo completo` (o `kit`) para dejarlo igual al zip |
| «Variable group was not found or is not authorized» | El grupo no se llama exactamente `sonarqube`, o falta el *Permit* del paso 6 |
| El pipeline todavía menciona `defectdojo` | Está ejecutando una rama o un commit anterior. Revise que el PR esté completo y ejecute sobre `main` |
| El stage *Resultados en SonarQube* no llega a SonarQube | `SONAR_URL` no es alcanzable desde el agente. Con el agente en Docker use `http://host.docker.internal:9000`, no `localhost` |
| «Could not find a pool with name …» | El pool del YAML no coincide con el suyo. Corríjalo en el bloque `pool:` del archivo y haga commit |
| «No agent found in pool …» o «Waiting for an available agent» | No hay agente Linux en línea. Abra Docker Desktop o vea el anexo B |
| SonarQube no levanta o se detiene | Falta memoria: Docker Desktop necesita unos 8 GB libres. Apague lo que no use (`docker compose -p defectdojo down -v`) |
| Una capa tarda mucho la primera vez | Está descargando imágenes. Las siguientes ejecuciones usan la caché del agente |

---

## Anexo A · Si no existe la organización de Azure DevOps

Es poco probable. Solo sirve para **Andes Market**: nunca suba código de la UCV a una organización personal.

1. Entre a https://dev.azure.com con su cuenta Microsoft → **Create new organization**, con un nombre como
   `ucv-devsecops-<equipo>`.
2. Cree un proyecto **privado** y siga el paso 3B.
3. Agregue a los integrantes: **Organization settings → Users → Add users**, con nivel *Basic*. Los primeros 5
   usuarios son gratuitos.
4. No configure facturación. Use el agente en Docker del anexo B.

## Anexo B · Agente en Docker en su computador

**Requisitos:** 16 GB de RAM, 4 núcleos y 40 GB libres. Docker Desktop con el motor WSL 2 y al menos 8 GB de
memoria. Todos los comandos son de PowerShell, desde la carpeta de su repo.

1. **Pool:** *Organization settings → Agent pools → Add pool* → **Self-hosted**, nombre **`Andes-Lab`**, con
   **Grant access permission to all pipelines**.
2. **PAT:** icono de usuario → **Personal access tokens → New Token**, con 7 días de vigencia y solo el alcance
   **Agent Pools: Read & manage**. Cópielo: se muestra una sola vez.
3. **Imágenes por adelantado** (de 20 a 40 min): `.\lab\agente-docker\preparar-imagenes.ps1`
4. **Agente:** `.\lab\agente-docker\levantar-agente.ps1`. Pide la URL de la organización y el PAT, y los guarda en
   `lab\agente-docker\.env`, que no se sube al repositorio. Verifique que `agente-docker` esté **Online**.
5. **SonarQube:** paso 4, con `SONAR_URL = http://host.docker.internal:9000`. Desde el contenedor del agente, su
   computador se llama `host.docker.internal`.

El agente arranca solo al abrir Docker Desktop. Para detenerlo y desregistrarlo:
`.\lab\agente-docker\levantar-agente.ps1 detener`.

| Síntoma | Solución |
|---|---|
| El agente no se registra (401, VS30063) | El PAT es de otra organización o le falta *Agent Pools: Read & manage*. Borre `lab\agente-docker\.env` y repita con un PAT nuevo |
| Gitleaks o Semgrep sin resultados, o «no such file or directory» | Levante el agente desde PowerShell, no desde WSL |
| SQL Server termina con el código 137 | Falta memoria en Docker Desktop |
| El despliegue a kind falla con «connection refused 127.0.0.1» | Levante el agente con el script de `lab\agente-docker`, que define las variables que necesita |

## Anexo C · Partir del pipeline completo de Andes Market

Para su módulo se recomienda el kit `seguridad-ci\` (guía `seguridad-ci\GUIA-CAPAS-EN-SU-PIPELINE.md`). Si un equipo
prefiere copiar `pipelines\` de Andes Market, revise:

- **Rutas:** `src/AndesMarket.sln`, `deploy/k8s`, `deploy/infra` y la lista de servicios del stage de contenedores.
- **Stages:** quite los que no apliquen (contenedores, Kubernetes, IaC) y ajuste `dependsOn`.
- **DAST:** apunte ZAP a un ambiente de prueba sin datos reales, en vez de `docker compose -p andes up`.
- **Despliegue:** reemplace el kind efímero por el despliegue real del módulo y mantenga el environment con
  aprobación.
- **Secretos:** nunca en el repositorio. Van en el grupo de variables como secretos o en Azure Key Vault.
