# Guía · agregar las capas de seguridad al pipeline de su módulo

(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026

En clase usamos `seguridad-ci/ejemplo-andes-market.yml` sobre Andes Market. Esta guía explica cómo llevar las mismas
capas (secretos, SAST, dependencias, contenedores, Kubernetes, IaC, DAST y SonarQube) al **repositorio de su
módulo**, con el kit `seguridad-ci`.

## Tres caminos

| Camino | Cuándo usarlo | Efecto en el equipo |
|---|---|---|
| **A · Pipeline paralelo en el mismo repo** (el del curso) | Puede agregar una carpeta al repo del módulo | Ninguno: es un pipeline aparte que solo puede fallar él mismo |
| **B · Pipeline paralelo con el kit en otro repo** | El repo del módulo es productivo y no quiere tocarlo | Ninguno: el módulo ni se entera |
| **C · Capas dentro del pipeline principal** | El equipo ya confía en los resultados (después del curso) | Un hallazgo puede detener el pipeline del equipo |

Empiece siempre por **A** o **B**. El camino **C** es el destino, no el punto de partida.

## Antes de empezar

| Necesita | Cómo lo consigue |
|---|---|
| Un agente Linux con Docker | El del curso (`lab\agente-docker`), el del pool de la UCV o `vmImage: ubuntu-latest` de Microsoft |
| SonarQube alcanzable desde ese agente | `.\lab\sonarqube\levantar-sonarqube.ps1 <nombre-del-modulo>` en su equipo, o el que entregue el docente |
| Permiso para crear pipelines y grupos de variables | Administrador del proyecto en Azure DevOps |

---

## Camino A · Pipeline paralelo en el mismo repo

### A1 · Copiar el kit (5 min)

Desde la raíz del repo de **su módulo**, en PowerShell (ajuste la ruta a su copia de Andes Market):

```powershell
git checkout -b seguridad-ci
Copy-Item -Recurse C:\ruta\a\andes-market\seguridad-ci .\seguridad-ci
git add seguridad-ci
git commit -m "Pipeline de seguridad paralelo (kit seguridad-ci)"
git push -u origin seguridad-ci
```

Abra el PR hacia `main` y complételo. El pipeline actual del módulo no cambia: el kit no lo llama ni comparte su
trigger.

**¿Ya tenía el kit de la sesión 4 (con DefectDojo)?** No copie encima: reemplace la carpeta completa con el script
de la versión 2, que además respalda la carpeta anterior y le muestra sus valores PERSONALICE:

```powershell
cd C:\curso\andes-market-v2          # carpeta donde descomprimió Andes_Market_repo_completo.zip
.\lab\actualizar-repo.ps1 -Destino C:\ruta\al\repo\del\modulo -Modo kit
```

El paso a paso está en `lab\LABORATORIO-ALUMNOS.md`. El pipeline conserva su nombre porque sigue apuntando a
`/seguridad-ci/pipeline.yml`.

### A2 · Personalizar `seguridad-ci\pipeline.yml` (10 a 20 min)

Busque la palabra **`PERSONALICE`**. Cada capa tiene uno o dos datos que dependen de su módulo:

| Capa | Plantilla | Qué ajustar | Ejemplos |
|---|---|---|---|
| Pool | — | `pool: name:` | `Andes-Lab`, el pool de la UCV, o `vmImage: ubuntu-latest` |
| 1 · Secretos | `capas/secretos.yml` | Nada | — |
| 2 · SAST | `capas/sast.yml` | `reglas`: conjuntos de Semgrep según el lenguaje | C#: `--config p/csharp` · Java: `--config p/java` · JavaScript/TypeScript: `--config p/javascript --config p/typescript` · Python: `--config p/python`. Agregue siempre `--config p/owasp-top-ten` |
| 3 · Dependencias | `capas/sca.yml` | `solucion`: el `.sln` en .NET; vacío en otros lenguajes | `src/MiModulo.sln`. Trivy reconoce solo `package-lock.json`, `pom.xml`, `requirements.txt`, `go.mod` y otros |
| 4 · Contenedores | `capas/contenedores.yml` | `imagenes`: una entrada por imagen | `nombre: api`, `dockerfile: src/Api/Dockerfile`, `contexto: .` |
| 5 · Kubernetes | `capas/kubernetes.yml` | `manifiestos` y `helmChart` | `deploy/k8s` · con Helm: la carpeta del chart y `helmChart: true` |
| 6 · DAST | `capas/dast.yml` | Nada en el YAML: la URL se escribe al ejecutar | Solo un ambiente de **prueba**, sin datos reales |
| 7 · IaC | `capas/iac.yml` | `directorios`, `politicas`, `bloqueantes` | `infra/terraform` · `iac/politicas` · `CKV2_ANDES_1` |
| SonarQube | `capas/sonarqube.yml` | `exclusiones` si tiene carpetas generadas | `**/bin/**,**/node_modules/**` |

**Si una capa no aplica** (por ejemplo, el módulo no usa contenedores), deje su parámetro en `false` o borre el
bloque `- ${{ if parameters.capaX }}:` completo. No deje una capa marcada apuntando a una ruta que no existe: falla.

### A3 · Grupo de variables `sonarqube` (5 min)

*Pipelines → Library → + Variable group*, nombre **`sonarqube`**:

| Variable | Valor |
|---|---|
| `SONAR_URL` | `http://host.docker.internal:9000` con el agente en Docker de su equipo; la URL del docente con un agente compartido |
| `SONAR_PROYECTO` | El nombre de su módulo (el mismo que usó en `levantar-sonarqube.ps1`) |
| `SONAR_TOKEN` | El token que entregó el script, **marcado como secreto** |
| `GATE_ACTIVO` | `false` (el gate parte en observación) |

### A4 · Crear el pipeline (5 min)

1. *Pipelines → New pipeline → Azure Repos Git →* su repo *→ Existing Azure Pipelines YAML file*.
2. *Branch:* `main` · *Path:* `/seguridad-ci/pipeline.yml` → *Continue* → menú junto a *Run* → **Save**.
3. *⋮ → Rename/move* → **`<modulo>-seguridad`** (el mismo nombre de siempre; para Andes Market,
   `andes-seguridad-<equipo>`).
4. **Run pipeline**: marque las capas que corresponden y deje *Activar el quality gate* sin marcar.
5. La primera vez, *This pipeline needs permission…* → **View → Permit** para el pool y el grupo `sonarqube`.

### A5 · Leer los resultados

| Dónde | Qué mira |
|---|---|
| Cada stage → paso *Quality gate · …* | Cuántos hallazgos críticos o altos habrían detenido el pipeline |
| *Artifacts* de la ejecución | Los reportes originales de cada herramienta, el SBOM y los SARIF |
| SonarQube → su proyecto | Issues propios y externos (de las demás herramientas) en un solo lugar, y el quality gate |

Anote esa primera cifra: es su **línea base** (entregable E4).

### A6 · De observación a bloqueo

Cuando la línea base esté gestionada (lo corregible, corregido; lo demás, con excepción justificada):

1. `GATE_ACTIVO = true` en el grupo `sonarqube`.
2. *Repos → Branches → main → Branch policies → Build validation → +* este pipeline, primero **Optional** y después
   **Required**.
3. Excepciones, siempre con motivo, responsable y fecha:

| Herramienta | Dónde se registra la excepción |
|---|---|
| Gitleaks | `.gitleaksignore` con el *fingerprint* |
| Semgrep | Comentario `// nosemgrep: <id-de-la-regla>` en la línea |
| Trivy | `.trivyignore` con `CVE-… exp:2026-12-31` |
| Checkov | `# checkov:skip=<ID>: motivo · responsable · fecha` en el recurso |
| SonarQube | *Accepted* en el issue (además de la excepción en la herramienta de origen) |

---

## Camino B · Kit en otro repo (el módulo no se toca)

1. Cree en el mismo proyecto un repo **`devsecops-plantillas`** y copie ahí la carpeta `seguridad-ci\`.
2. En `seguridad-ci\pipeline-repo-aparte.yml`, cambie el recurso del módulo:

   ```yaml
   resources:
     repositories:
     - repository: modulo
       type: git
       name: MiProyecto/mi-modulo      # <proyecto>/<repo del módulo>
       ref: main
   ```

3. Personalice las capas igual que en A2.
4. Cree el pipeline desde **`devsecops-plantillas`** con el path `/seguridad-ci/pipeline-repo-aparte.yml` y nómbrelo
   `<modulo>-seguridad`.
5. La primera vez, autorice el acceso al repo del módulo (*Permit*).

El pipeline hace checkout de los dos repos: el kit en `s/kit` y el módulo en `s/codigo`.

---

## Camino C · Las capas dentro del pipeline principal (después del curso)

Cuando el equipo confía en los resultados, las capas pasan al pipeline que ya tiene el módulo y el despliegue espera
a que terminen. El kit sigue en `seguridad-ci\`: solo cambia **quién llama a las plantillas**.

1. Copie el bloque `variables:` de `seguridad-ci\pipeline.yml` (las `IMG_…`, `CODIGO`, `KIT`, `RES` y el grupo
   `sonarqube`) al `azure-pipelines.yml` del módulo.
2. Si su pipeline no tiene `stages:` (solo `steps:`), conviértalo: su build pasa a ser un stage.
3. Agregue las capas como stages y haga que el despliegue dependa de ellas:

```yaml
stages:
- stage: Build                         # su stage actual
  jobs:
  - job: build
    steps:
    - script: dotnet build src/MiModulo.sln

- stage: Secretos
  dependsOn: []                        # corre en paralelo con el build
  jobs:
  - template: seguridad-ci/capas/secretos.yml
    parameters: { bloquear: false }

- stage: SAST
  dependsOn: []
  jobs:
  - template: seguridad-ci/capas/sast.yml
    parameters: { bloquear: false, reglas: --config p/csharp --config p/owasp-top-ten }

- stage: SCA
  dependsOn: []
  jobs:
  - template: seguridad-ci/capas/sca.yml
    parameters: { bloquear: false, solucion: src/MiModulo.sln }

- stage: Deploy                        # su despliegue actual
  dependsOn: [ Build, Secretos, SAST, SCA ]   # no despliega si una capa con gate activo falla
  jobs:
  - deployment: produccion
    environment: mi-modulo-prod        # con Approvals
    strategy:
      runOnce:
        deploy:
          steps:
          - script: echo "su despliegue"
```

4. Empiece con `bloquear: false` en todas las capas. Active una capa a la vez, empezando por secretos.

**Para toda la organización:** con *Environments → Approvals and checks → Required template*, el environment de
producción solo acepta pipelines que extienden una plantilla aprobada (`extends`). Es la forma de que ningún equipo
pueda saltarse las capas.

---

## Problemas frecuentes

| Problema | Solución |
|---|---|
| *Could not find …/comun/preparar.yml* | Falta la carpeta `seguridad-ci\comun\`: copie el kit **completo** |
| *Could not find a pool with name …* | El pool del YAML no existe o el pipeline no tiene permiso (*Agent pools → pool → Security*) |
| La capa de dependencias no encuentra nada | En .NET falta `solucion`; en otros lenguajes, el archivo de dependencias no está en el repo |
| *Sin SONAR_URL o SONAR_TOKEN* en el stage de SonarQube | El grupo no se llama exactamente `sonarqube` o no se autorizó (*Permit*) |
| El scanner no llega a SonarQube | `SONAR_URL` con `localhost` en vez de `host.docker.internal`, o el agente no se recreó |
| La capa de contenedores falla al construir | Revise `dockerfile` y `contexto`: son rutas desde la raíz del repo |
| Todo en verde y sin hallazgos | Sospeche: mire el log de la herramienta. Suele ser una ruta mal puesta y la herramienta no revisó nada |
