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
| `capas/*.yml` | Una plantilla por capa: secretos, SAST, dependencias, contenedores, Kubernetes y DAST |
| `comun/*.yml`, `scripts/` | Preparación del job, carga a DefectDojo y quality gate |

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
3. **Pipelines → Library**: grupo de variables `defectdojo` con `DD_URL`, `DD_TOKEN` (secreta),
   `DD_PRODUCTO` (el nombre de su módulo) y `GATE_ACTIVO = false`.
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
    - template: capas/contenedores.yml  # la plantilla trae los pasos, DefectDojo y el gate
      parameters:
        bloquear: ${{ parameters.bloquear }}
        imagenes:
        - nombre: api
          dockerfile: src/Api/Dockerfile
          contexto: .
```

Para una herramienta nueva, copie una plantilla de `capas/` y mantenga su esquema: `preparar` → herramienta →
`defectdojo` → `gate.py` → `publish`.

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
capas corren igual, pero DefectDojo tiene que ser alcanzable desde internet. Si no lo es, deje `DD_URL` vacía y
revise los reportes en los artefactos del pipeline.
