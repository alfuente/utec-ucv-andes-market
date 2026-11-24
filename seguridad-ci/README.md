# seguridad-ci · pipeline de seguridad paralelo

(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026

Kit para agregar las capas de seguridad del curso a **su** módulo **sin tocar el pipeline que ya tiene**. Es un
pipeline aparte en Azure DevOps: no despliega, no usa service connections, no se dispara solo y su quality gate
solo puede romper este pipeline.

| Archivo | Para qué |
|---|---|
| `pipeline.yml` | Opción A: el kit va dentro del repo del módulo (carpeta `seguridad-ci/`) |
| `pipeline-repo-aparte.yml` | Opción B: el kit va en un repo de plantillas y el repo del módulo no se toca |
| `pipeline-base.yml` | Para quien no tiene pipeline: restaurar, compilar y probar (.NET) |
| `ejemplo-andes-market.yml` | Ejemplo resuelto con las rutas de Andes Market (el de las demos) |
| `capas/*.yml` | Una plantilla por capa: secretos, SAST, dependencias, contenedores, Kubernetes, DAST e IaC (Checkov) |
| `capas/sonarqube.yml` | Desde la sesión 5: análisis de SonarQube e importación de los SARIF de todas las capas |
| `comun/preparar.yml`, `scripts/` | Preparación del job, normalización de SARIF y quality gates |
| `GUIA-CAPAS-EN-SU-PIPELINE.md` | Paso a paso para agregar estas capas al pipeline de **su** módulo |

## ¿Por dónde parto?

| Su situación | Qué hace |
|---|---|
| Tengo proyecto y pipeline | Opción A (o B si el repo es productivo) apuntando a su repo |
| Tengo proyecto, pero no pipeline | Primero `pipeline-base.yml` para compilar y probar; después el pipeline paralelo |
| No tengo proyecto | Trabaje sobre su copia de Andes Market con `ejemplo-andes-market.yml` (`lab/LABORATORIO-ALUMNOS.md`) |

## Crear el pipeline paralelo (opción A, 15 min)

1. Copie la carpeta `seguridad-ci/` en la raíz del repo del módulo, en una rama nueva, y haga el PR.
2. Busque `PERSONALICE` en `pipeline.yml` y ajuste el pool, la solución .NET, las imágenes y la carpeta de
   manifiestos.
3. **Pipelines → Library**: grupo de variables `sonarqube` con `SONAR_URL`, `SONAR_TOKEN` (secreta),
   `SONAR_PROYECTO` (el nombre de su módulo) y `GATE_ACTIVO = false`.
4. **Pipelines → New pipeline** → su repo → **Existing Azure Pipelines YAML file** → `/seguridad-ci/pipeline.yml`.
5. **Run**: marque las capas de la sesión y deje *bloquear* sin marcar. Autorice el pool y el grupo de variables
   la primera vez (*Permit*).
6. Renombre el pipeline a `<modulo>-seguridad` (**⋮ → Rename/move**).

El pipeline actual del módulo sigue igual: este pipeline no lo llama, no lo modifica y no comparte su trigger.

## Cómo se agrega una capa

Cada capa es un bloque de `stages` que se activa con su parámetro. Para sumar la capa de contenedores en la
sesión 5 basta con marcar *Capa 4 · Contenedores* al ejecutar, o cambiar su `default` a `true`:

```yaml
- ${{ if parameters.capaContenedores }}:
  - stage: Contenedores
    dependsOn: []                       # corre en paralelo con las demás capas
    jobs:
    - template: capas/contenedores.yml  # la plantilla trae los pasos, el SARIF y el gate
      parameters:
        bloquear: ${{ parameters.bloquear }}
        imagenes:
        - nombre: api
          dockerfile: src/Api/Dockerfile
          contexto: .
```

Para una herramienta nueva, copie una plantilla de `capas/` y mantenga su esquema: `preparar` → herramienta →
SARIF en `sarif/` → `gate.py` → `publish`.

## Resultados en SonarQube (desde la sesión 5)

Cada capa deja, además de su reporte, un **SARIF** en la carpeta `sarif/` de su artefacto. El stage
**Resultados en SonarQube** espera a las capas marcadas, normaliza esos SARIF (`scripts/sarif-a-sonar.py`), ejecuta
el análisis propio de SonarQube (código, Dockerfiles, Kubernetes, Terraform y Bicep) y evalúa su quality gate
(`scripts/sonar-gate.py`) con la misma lógica de observación o bloqueo.

1. SonarQube alcanzable desde el agente: `.\lab\sonarqube\levantar-sonarqube.ps1` (Windows) o `lab/sonarqube/levantar-sonarqube.sh` (Linux) lo levanta y entrega el token.
2. Grupo de variables `sonarqube`: `SONAR_URL`, `SONAR_TOKEN` (secreta), `SONAR_PROYECTO` y `GATE_ACTIVO`.
3. Marque *Resultados en SonarQube* al ejecutar (viene marcado por defecto).

Límites: SonarQube Community no indexa archivos JSON, así que los hallazgos sobre `appsettings.json` o
`packages.lock.json` no se importan (siguen en el artefacto). De las imágenes solo pasan los críticos y altos,
anclados a la línea 1 de su Dockerfile.

## Cuándo se ejecuta

| Etapa | Configuración | Efecto en el equipo |
|---|---|---|
| Sesión 4 | A mano (`trigger: none`) | Ninguno |
| Opcional | Horario nocturno (`schedules`, comentado en el YAML) | Ninguno: corre fuera del horario de trabajo |
| Sesión 5 | Validación de PR **opcional**: *Repos → Branches → main → Branch policies → Build validation → +*, este pipeline, *Policy requirement: Optional* | El PR muestra el resultado, pero no se bloquea |
| Cuando el equipo decida | Gate activo (`GATE_ACTIVO = true`) y validación **Required** | Un PR con críticos o altos no se integra |
| Después del curso | Pasar las capas al pipeline principal con `extends` o `template` | El pipeline paralelo se retira |

## Agentes

Las plantillas necesitan un agente Linux con Docker: el de `lab/agente`, el de `lab/agente-docker` o una VM de la
empresa (ver el anexo de `lab/LABORATORIO-ALUMNOS.md`). Con agentes de Microsoft (`vmImage: ubuntu-latest`) las
capas corren igual, pero SonarQube tiene que ser alcanzable desde internet. Si no lo es, desmarque *Resultados en
SonarQube* y revise los reportes en los artefactos del pipeline.

## Versión 2.1 · ejecuciones más rápidas (rama `v2.1-rapido`, en prueba)

Las capas guardan entre ejecuciones lo que antes se descargaba cada vez, en tres volúmenes de Docker del agente:

| Volumen | Qué guarda | Antes |
|---|---|---|
| `seguridad-ci-trivy` | Base de vulnerabilidades y reglas de Trivy | Se descargaba en **cada** escaneo: dos en la capa 3 y uno por imagen en la capa 4 |
| `seguridad-ci-sonar` | JRE y plugins del scanner de SonarQube | Se descargaban en cada análisis |
| `seguridad-ci-nuget` | Paquetes NuGet de `dotnet restore` (capa 3) | Se descargaban en cada ejecución |

No cambia ningún parámetro ni valor PERSONALICE. La primera ejecución tarda lo mismo; las siguientes, menos. Para
borrar las cachés: `docker volume rm seguridad-ci-trivy seguridad-ci-sonar seguridad-ci-nuget`.
