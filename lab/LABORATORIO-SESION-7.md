# Laboratorio de la sesión 7 · seguridad en infraestructura como código

(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026 · lunes 30 de noviembre · 17:00 a 19:00 (Lima)

En la sesión 6 describimos Andes Market como código. Hoy revisamos ese código **antes** de que llegue a la nube: con
**Checkov**, con las reglas de IaC de **SonarQube** y con una **política propia** de la organización que bloquea el
PR. Los resultados siguen centralizados en SonarQube.

| Paso | Qué | Tiempo |
|---|---|---|
| C1 | Checkov sobre tres tipos de IaC | 15 min |
| C2 | Checkov y SonarQube en el pipeline | 10 min |
| C3 | Corregir la configuración de nube de referencia | 20 min |
| C4 | Política propia de la organización | 15 min |
| C5 | Supresión justificada | 5 min |
| C6 | La política como gate del PR | 10 min |

**Antes de empezar**

- Todos los comandos son de **PowerShell**, en Windows con Docker Desktop abierto, desde la **raíz del repositorio**.
- `git pull` en `main`.
- SonarQube encendido: `docker compose -f lab\sonarqube\docker-compose.yml up -d`.
- Imagen de Checkov descargada: `docker pull bridgecrew/checkov:3.3.29`.
- Defina una vez, en la ventana de PowerShell, esta función para no repetir el `docker run` (dura mientras la
  ventana esté abierta):

```powershell
function checkov { docker run --rm -v "${PWD}:/src" -w /src bridgecrew/checkov:3.3.29 --compact --quiet @args }
```

---

## C1 · Checkov sobre tres tipos de IaC (15 min)

Desde la raíz del repo:

```powershell
checkov -d deploy/infra                    # configuración de nube de referencia (Bicep, solo análisis)
checkov -d deploy/k8s                      # manifiestos de Kubernetes
checkov -d lab/terraform                   # Terraform real del laboratorio (Azure y Azure DevOps)
checkov -d iac/terraform-docker            # el Terraform de la sesión 6
```

Las rutas van con `/` porque Checkov corre dentro del contenedor (Linux). Para contar los checks fallidos de una
carpeta: `(checkov -d deploy/infra | Select-String "FAILED for resource").Count`.

Complete la tabla y relacione los hallazgos de Bicep con el catálogo de amenazas del modelo (almacenamiento público,
SQL abierto a internet, TLS antiguo, ACR con usuario admin, Key Vault público):

| Carpeta | Checks fallidos | Tres hallazgos más graves según el equipo | ¿Estaba en el modelo de amenazas? |
|---|---|---|---|
| `deploy/infra` | | | |
| `deploy/k8s` | | | |
| `lab/terraform` | | | |
| `iac/terraform-docker` | | | |

Pregunta: `iac/terraform-docker` publica la tienda vulnerable en todas las interfaces de su equipo
(`ip_publicacion = "0.0.0.0"`). ¿Lo detectó Checkov? ¿Por qué?

## C2 · Checkov y SonarQube en el pipeline (10 min, corre mientras hace C3)

Ejecute su pipeline de seguridad con **Capa 7 · IaC** y **Resultados en SonarQube** marcadas (las demás pueden ir
sin marcar). En `seguridad-ci/ejemplo-andes-market.yml` la capa revisa `deploy/infra`, `iac/terraform-docker` y
`deploy/k8s`; en su `pipeline.yml`, ajuste `directorios` a las carpetas de IaC de su módulo.

En SonarQube → su proyecto → **Issues**:

- *Language → Azure Resource Manager* y *Terraform*: reglas **propias** de SonarQube sobre `main.bicep` y los `.tf`.
- Issues externos de **Checkov** sobre los mismos archivos.

Compare un recurso concreto, por ejemplo la cuenta de almacenamiento `storage` de `main.bicep`: ¿qué reporta cada
herramienta? ¿Hay algo que solo vea una de las dos?

## C3 · Corregir la configuración de nube de referencia (20 min)

En una rama `lab6/bicep`, corrija en `deploy/infra/main.bicep` al menos estos cinco problemas:

1. La cuenta de almacenamiento permite acceso público a blobs y TLS 1.0, y acepta HTTP.
2. El contenedor `documentos` es público.
3. Azure SQL tiene acceso público, TLS 1.0 y una regla de firewall que abre todo internet.
4. El registro de imágenes (ACR) tiene el usuario admin habilitado.
5. Key Vault usa *access policies* en vez de RBAC y está abierto a internet.

Vuelva a correr Checkov sobre `deploy/infra` y anote cuántos checks fallidos quedan. Después, ejecute el pipeline
sobre la rama y compare el panel de SonarQube.

> No hace falta desplegar en Azure: el objetivo es que el problema se detecte y se corrija **antes** del despliegue.

## C4 · Política propia de la organización (15 min)

Las herramientas traen reglas generales. Cada organización tiene además las suyas. En `iac/politicas/` hay dos:

| Archivo | Regla | Revisa |
|---|---|---|
| `andes_puertos_localhost.yaml` (`CKV2_ANDES_1`) | Los contenedores publican sus puertos solo en `127.0.0.1` | `docker_container` de Terraform |
| `andes_etiqueta_responsable.yaml` (`CKV2_ANDES_2`) | Todo grupo de recursos de Azure lleva la etiqueta `responsable` | `azurerm_resource_group` |

```powershell
checkov -d iac/terraform-docker -d lab/terraform --external-checks-dir iac/politicas --check CKV2_ANDES_1,CKV2_ANDES_2
```

1. Lea los dos YAML y explique cómo cada uno expresa su regla.
2. Corrija el código para que ambos pasen: en `iac/terraform-docker/variables.tf`, `ip_publicacion` en
   `"127.0.0.1"`; en `lab/terraform/vm.tf`, la etiqueta `responsable` en el grupo de recursos.
3. Escriba una **tercera política** del equipo. Ideas: los grupos de recursos llevan además la etiqueta
   `clasificacion`; ningún `docker_container` usa `privileged = true`; ningún contenedor de Terraform usa una imagen
   sin versión. Pruébela con un caso que falle y otro que pase.

## C5 · Supresión justificada (5 min)

Elija un hallazgo de `lab/terraform` que el equipo considere aceptable para una VM de laboratorio que se apaga todas
las noches y se destruye al terminar el curso. Agréguelo dentro del bloque del recurso:

```hcl
resource "azurerm_linux_virtual_machine" "lab" {
  # checkov:skip=CKV_AZURE_XX: VM de laboratorio sin datos reales, se destruye el 04/12 · responsable: <nombre> · revisar: 2026-12-04
  ...
```

Vuelva a correr Checkov: el check aparece como **SKIPPED** con su justificación. Una supresión sin motivo, sin
responsable o sin fecha no se acepta en el PR.

## C6 · La política como gate del PR (10 min)

1. En el YAML de su pipeline de seguridad, en el stage `IaC`, deje:

   ```yaml
           politicas: iac/politicas
           bloqueantes: 'CKV2_ANDES_1,CKV2_ANDES_2'
   ```

2. *Repos → Branches → main → Branch policies → Build validation → +*: su pipeline de seguridad, *Policy
   requirement: **Required***. En el grupo de variables `defectdojo` (o al ejecutar), active el gate:
   `GATE_ACTIVO = true`.
3. Abra un PR desde una rama que **vuelva** a poner `ip_publicacion = "0.0.0.0"`: el paso *Quality gate · IaC* falla
   y el PR no se puede completar.
4. Corrija en la misma rama: el PR pasa.
5. Al terminar el laboratorio, vuelva la validación a *Optional* si su equipo aún no está listo para bloquear.

---

## Secretos en el estado (discusión de cierre)

En la sesión 6 vio la clave de `sa` en `terraform.tfstate`. Ninguna de las herramientas de hoy revisa el estado. Responda
en equipo:

- ¿Dónde debería vivir el estado de un Terraform real en Azure y quién debería poder leerlo?
- ¿Cómo evitaría que la clave llegue al estado o, si llega, que sirva de algo?

## Entregable

- Tabla de C1 completa y la respuesta sobre `ip_publicacion`.
- Diff de `main.bicep` con las cinco correcciones y el antes y después de Checkov.
- Su tercera política (YAML) con la evidencia de un caso que falla y otro que pasa.
- Captura del PR bloqueado por el gate y del PR corregido.

## Problemas frecuentes

| Síntoma | Causa y solución |
|---|---|
| *checkov no se reconoce* | Cerró la ventana de PowerShell: vuelva a definir la función del inicio |
| *invalid reference format* o rutas vacías | Ejecute desde la raíz del repo; si la ruta tiene espacios, la función ya la entrega entre comillas |
| La política propia no aparece en los resultados | Falta `--external-checks-dir iac/politicas`, o el ID de `--check` no coincide con el del YAML |
| Checkov no informa severidad | Es normal sin una API key de la plataforma comercial: por eso el gate usa una lista de checks bloqueantes |
| SonarQube no muestra issues de Bicep | Revise que `deploy/infra` no esté en `sonar.exclusions` y que el log del scanner mencione el sensor de Azure Resource Manager |
| El gate no bloquea | `GATE_ACTIVO` no está en `true` o la validación de la rama sigue en *Optional* |
