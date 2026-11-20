# Laboratorio de la sesión 5 · contenedores, Kubernetes e introducción a IaC

(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026 · viernes 20 de noviembre

Desde hoy los resultados de todas las herramientas se revisan en **SonarQube**, que reemplaza a DefectDojo.
SonarQube hace dos trabajos a la vez:

1. **Analiza** el repositorio con sus propias reglas, también para Dockerfiles, manifiestos de Kubernetes,
   Terraform y Bicep.
2. **Centraliza**: importa en el mismo proyecto los hallazgos de Hadolint, Trivy, Kubescape y las demás capas
   (formato SARIF), y decide con su *quality gate* si el pipeline pasa.

| Parte | Tema | Tiempo |
|---|---|---|
| 0 | SonarQube como lugar central de resultados | 20 min |
| 5A | Seguridad en contenedores y Kubernetes | 70 min |
| 5B | Infraestructura como código con Terraform | 75 min |

> **Advertencia.** Andes Market es vulnerable a propósito. Todo corre en su equipo: no publique los puertos fuera
> de su red ni use estos secretos en otro lugar.

**Antes de empezar**

- Todos los comandos son de **PowerShell**, en Windows con **Docker Desktop** abierto, desde la **raíz del
  repositorio** (la carpeta que contiene `docker-compose.yml`).
- Traiga los cambios: `git pull` en `main`. Son nuevos `lab\sonarqube\`, `iac\`, `seguridad-ci\capas\sonarqube.yml`,
  `seguridad-ci\capas\iac.yml` y los scripts de `seguridad-ci\scripts\`.
- Si PowerShell no deja ejecutar los scripts `.ps1`, habilítelos solo para esta ventana:
  `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass`.
- Necesita unos **10 GB de RAM libres** para SonarQube, kind y Andes Market a la vez. Con 8 GB, haga 5A y 5B por
  separado y apague lo que no use (ver *Limpieza*).

Los pasos `bash:` que verá en los YAML del pipeline **no** se ejecutan en su Windows: corren dentro del agente, que es
un contenedor Linux. Usted solo escribe comandos de PowerShell.

---

## Parte 0 · SonarQube como lugar central de resultados (20 min)

### 0.1 Levantar SonarQube (5 min, más la espera)

```powershell
.\lab\sonarqube\levantar-sonarqube.ps1
```

El script levanta SonarQube Community Build en `http://localhost:9000`, cambia la clave inicial de `admin` por una
aleatoria (queda en `lab\sonarqube\.credenciales`, fuera del repositorio), crea el proyecto `andes-market`, le asocia
el quality gate **Andes-Seguridad** y genera un **token de análisis que solo sirve para ese proyecto**. Copie los
tres valores que muestra al final.

Si trabaja sobre su módulo, pase el nombre del proyecto: `.\lab\sonarqube\levantar-sonarqube.ps1 mi-modulo`.

**¿Dónde corre su agente?** SonarQube tiene que estar donde el agente lo alcance:

| Agente | SonarQube |
|---|---|
| En su computador (`lab\agente-docker`) | El suyo, levantado con el script de este paso |
| Compartido (pool de la UCV o VM del curso) | No lo levante: el docente le entrega `SONAR_URL`, el proyecto de su equipo y su token |

### 0.2 Grupo de variables `sonarqube` (5 min)

*Pipelines → Library → + Variable group* → nombre **`sonarqube`**:

| Variable | Valor |
|---|---|
| `SONAR_URL` | `http://host.docker.internal:9000` con el agente en Docker de su computador · la URL que entregue el docente con un agente compartido |
| `SONAR_PROYECTO` | `andes-market` (o el nombre de su módulo) |
| `SONAR_TOKEN` | el token del paso 0.1, **marcado como secreto** (candado) |

Recree el contenedor del agente para que tome la variable nueva `SONAR_RED`:

```powershell
docker compose -f lab\agente-docker\docker-compose.yml up -d
```

**DefectDojo:** en el grupo `defectdojo`, deje `DD_URL` vacía. El pipeline omite la carga y no falla.

### 0.3 Qué cambió en el pipeline (5 min de lectura)

Abra `seguridad-ci\ejemplo-andes-market.yml` (o su `seguridad-ci\pipeline.yml`) y ubique:

- El parámetro **Resultados en SonarQube** (`capaSonar`) y el stage `SonarQube`, que espera a las demás capas.
- En cada capa, una línea nueva que deja un reporte **SARIF** en la carpeta `sarif/` del artefacto.
- `seguridad-ci\scripts\sarif-a-sonar.py`, que ajusta las rutas de los SARIF para que SonarQube los acepte.
- `seguridad-ci\scripts\sonar-gate.py`, que consulta el quality gate con la misma lógica de observación o bloqueo.

Si su pipeline salió del kit antes de hoy, copie de nuevo la carpeta `seguridad-ci\` completa a su repo, en una
rama, y haga el PR.

---

## Laboratorio 5A · Seguridad en contenedores y Kubernetes (70 min)

### A1 · Escanear una imagen a mano (15 min)

Trabaje sobre la imagen **web** de Andes Market. Anote los resultados en la tabla de la sección A2.

```powershell
# 1) Buenas prácticas del Dockerfile
Get-Content src\Web\Dockerfile | docker run --rm -i hadolint/hadolint:v2.15.0

# 2) Configuración insegura del Dockerfile (usuario root, sin HEALTHCHECK, etc.)
docker run --rm -v "${PWD}:/src:ro" aquasec/trivy:0.76.0 config /src/src/Web

# 3) Vulnerabilidades de la imagen construida (solo altas y críticas)
docker build -t andes-web:antes src\Web
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock aquasec/trivy:0.76.0 `
  image --severity HIGH,CRITICAL --ignore-unfixed andes-web:antes

# 4) Usuario con que corre y tamaño
docker run --rm --entrypoint id andes-web:antes
docker image ls andes-web
```

Preguntas para el equipo: ¿de dónde viene cada vulnerabilidad: del sistema base, de `curl` o del código .NET?
¿Cuáles se corrigen cambiando el Dockerfile y cuáles solo actualizando dependencias?

### A2 · Endurecer el Dockerfile (15 min)

En una rama `lab5/imagen-web`, modifique `src\Web\Dockerfile` para que:

1. la imagen final **no corra como root**;
2. no instale herramientas que la aplicación no necesita (`curl`);
3. use una **imagen base mínima** para ASP.NET 8;
4. no fije `ASPNETCORE_ENVIRONMENT=Development` (falla AM-11 del catálogo).

Pista: las imágenes de .NET 8 definen la variable `APP_UID`, y existe la variante `aspnet:8.0-noble-chiseled`, sin
shell ni gestor de paquetes. Construya `andes-web:despues` (`docker build -t andes-web:despues src\Web`), repita los
escaneos de A1 cambiando el nombre de la imagen y complete:

| Medida | Antes | Después |
|---|---|---|
| Hallazgos de Hadolint | | |
| Configuraciones de Trivy (HIGH/CRITICAL) | | |
| Vulnerabilidades de la imagen (HIGH/CRITICAL) | | |
| Usuario con que corre | | |
| Tamaño de la imagen | | |

En la imagen *chiseled* no existe el comando `id`: para ver el usuario use
`docker image inspect andes-web:despues --format '{{.Config.User}}'`.

Compruebe que la tienda sigue funcionando con la imagen nueva: `docker compose -p andes up -d --build` y abra
`http://localhost:8080` (después puede bajarla con `docker compose -p andes down` para liberar memoria).

### A3 · Pipeline con contenedores, Kubernetes y SonarQube (20 min, corre mientras hace A4)

1. **Run pipeline** sobre su pipeline de seguridad con: *Capa 4 · Contenedores*, *Capa 5 · Kubernetes* y
   *Resultados en SonarQube* marcadas; el resto puede quedar sin marcar para que sea más rápido. *bloquear* sin marcar.
2. La primera vez, **Permit** para el grupo de variables `sonarqube`.
3. Al terminar, abra `http://localhost:9000` → **andes-market** y revise:
   - **Issues**, filtrando por *Language → Docker* y *Kubernetes*: son las reglas **propias** de SonarQube.
   - Los issues **externos**, importados desde SARIF: en el detalle del issue, la regla lleva el nombre de la
     herramienta que lo encontró (Hadolint, Trivy, Kubescape, Gitleaks, Semgrep).
   - El **quality gate** Andes-Seguridad del proyecto y el log del paso *Quality gate · SonarQube* del pipeline.
4. Busque un mismo problema encontrado por tres herramientas: por ejemplo, el DaemonSet privilegiado de
   `deploy\k8s\08-recolector-logs.yaml` o un contenedor que corre como root.
5. **Gestione un hallazgo** en SonarQube: elija uno que el equipo considere aceptable en el laboratorio, cámbielo a
   *Accepted* y escriba la justificación, el responsable y la fecha de revisión en el comentario.

### A4 · Kubernetes en ejecución: Kubescape y Pod Security Standards (20 min)

```powershell
.\deploy\kind\desplegar.ps1                     # 10 a 15 min la primera vez
kubectl -n andes-market get pods
```

**Kubescape sobre el clúster vivo** (no sobre los archivos):

```powershell
kind export kubeconfig --name andes-lab --internal --kubeconfig .\kubeconfig-interno
docker run --rm --network kind -v "${PWD}\kubeconfig-interno:/tmp/kubeconfig:ro" -e KUBECONFIG=/tmp/kubeconfig `
  quay.io/kubescape/kubescape-cli:v4.0.15 scan framework nsa --include-namespaces andes-market
Remove-Item .\kubeconfig-interno
```

Compare con lo que encontró la capa 5 sobre los YAML. ¿Qué ve Kubescape en el clúster que no estaba en los archivos?

**Pod Security Standards** (admisión de Kubernetes):

```powershell
# 1) ¿Qué rechazaría el nivel restricted? (simulación: no cambia nada)
kubectl label --dry-run=server --overwrite ns andes-market pod-security.kubernetes.io/enforce=restricted

# 2) Aplicar baseline (bloquea privilegiados, hostPath, hostPID...) y solo advertir restricted
kubectl label --overwrite ns andes-market `
  pod-security.kubernetes.io/enforce=baseline pod-security.kubernetes.io/warn=restricted

# 3) Forzar que el DaemonSet privilegiado vuelva a crear su pod
kubectl -n andes-market delete pod -l app=recolector-logs
kubectl -n andes-market get events --field-selector reason=FailedCreate | Select-Object -Last 5
```

Preguntas: ¿por qué no conviene aplicar **restricted** de inmediato a este namespace? ¿Qué tendría que cambiar en
`deploy\k8s\03-deployments.yaml` para poder hacerlo?

### Entregable de 5A

- La tabla de A2 completa y el diff del Dockerfile.
- Captura del proyecto en SonarQube con el quality gate y un issue importado.
- El hallazgo gestionado en A3 (estado y justificación).
- Respuesta a las dos preguntas de A4.

---

## Laboratorio 5B · Infraestructura como código con Terraform (75 min)

En `iac\terraform-docker\` está Andes Market descrito en Terraform: la red, SQL Server, la carga inicial de la base y
siete servicios, sobre el Docker Desktop de su equipo y sin costo de nube. Usa las imágenes que construye
`docker compose -p andes build` (o `.\deploy\kind\desplegar.ps1`, que ya las construyó).

### B1 · Primer despliegue (15 min)

```powershell
docker compose -p andes build                   # si no las construyó en 5A (10 a 20 min la primera vez)
Set-Location iac\terraform-docker
terraform init
terraform plan
terraform apply                                 # escriba yes
```

Abra `http://localhost:18080`. Los puertos 180xx no chocan con `docker compose` (8080) ni con kind.

Lea `main.tf` y ubique: el recurso de red, el `healthcheck` y `wait` de SQL Server, el contenedor de carga inicial
que corre una sola vez, y el `for_each` que crea los siete servicios a partir de un mapa.

### B2 · Idempotencia (5 min)

```powershell
terraform apply
```

Debe decir *No changes*. Explique con sus palabras por qué el segundo `apply` no hace nada y qué haría un script con
siete `docker run` si lo ejecutara dos veces.

### B3 · Un cambio declarado en el código (10 min)

```powershell
Copy-Item terraform.tfvars.ejemplo terraform.tfvars
notepad terraform.tfvars
```

Descomente el mapa `servicios` y quite `notifications`, o cambie el puerto de `web` a `18088`. Ejecute
`terraform plan` y lea el resumen: qué crea (`+`), qué destruye (`-`) y qué reemplaza (`-/+`). Aplique.

### B4 · Drift: alguien cambió la infraestructura a mano (10 min)

```powershell
docker rm -f tf-catalog
terraform plan                                  # Terraform detecta la diferencia entre el estado y la realidad
terraform apply                                 # la infraestructura vuelve a lo que dice el código
```

### B5 · El estado (10 min)

```powershell
terraform state list
terraform state show docker_container.sqlserver | Select-String -Pattern "env" -Context 0,3
```

¿Aparece la clave de `sa`? La variable está marcada `sensitive`, pero el estado la guarda en claro. Anote dónde vive
hoy ese archivo (`Get-ChildItem terraform.tfstate`) y quién podría leerlo: es el punto de partida de la sesión del
lunes.

### B6 · Plan y apply desde el pipeline (20 min)

1. Libere los nombres de los contenedores: `terraform destroy` (el pipeline usa **su propio estado**, en un volumen de
   Docker del agente, y crearía los mismos contenedores).
2. *Pipelines → Environments → New environment* → **`andes-iac`** → *⋮ → Approvals and checks → Approvals* →
   agréguese como aprobador.
3. *Pipelines → New pipeline* → su repo → *Existing Azure Pipelines YAML file* → `/iac/terraform-docker/pipeline.yml`.
   Ajuste el `pool` si no es `Andes-Lab`.
4. **Run** con *Acción = plan-y-apply*. Lea el paso **Plan legible** antes de aprobar y apruebe en el environment.
5. Abra `http://localhost:18080`: ahora la desplegó el pipeline.

### B7 · Un cambio de infraestructura revisado por PR (5 min, o tarea)

En una rama, cambie `ip_publicacion` en `variables.tf` a `"127.0.0.1"`, haga el PR y ejecute el pipeline con
*Acción = plan* sobre la rama. Complete el PR solo si el plan muestra lo esperado y después ejecute *plan-y-apply*
sobre `main`. Opcional: agregue el pipeline como *Build validation* opcional de `main`.

### Entregable de 5B

- Captura de `terraform plan` en B3 y en B4.
- Respuestas de B2 y B5.
- Ejecución del pipeline con el plan y la aprobación (B6).

---

## Limpieza (al final o si le falta memoria)

Desde la raíz del repositorio:

```powershell
Push-Location iac\terraform-docker; terraform destroy; Pop-Location     # Andes Market de Terraform (local)
docker compose -p andes down                                            # Andes Market de docker compose
kind delete cluster --name andes-lab                                    # clúster de 5A
docker compose -f lab\sonarqube\docker-compose.yml stop                 # SonarQube (déjelo para el lunes)
```

Para borrar lo que desplegó el pipeline: ejecútelo con *Acción = destruir*.

## Problemas frecuentes

| Síntoma | Causa y solución |
|---|---|
| *...no se puede cargar porque la ejecución de scripts está deshabilitada* | `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass` y repita |
| *python no se reconoce* | Instale Python 3.9 o superior desde python.org con *Add to PATH*, o desactive el alias de la Microsoft Store en *Configuración → Aplicaciones → Alias de ejecución* |
| SonarQube no pasa de *starting* | Falta memoria: cierre kind o Andes Market y espere. Revise `docker logs sonarqube` |
| `max virtual memory areas vm.max_map_count` en los logs | `wsl -d docker-desktop sysctl -w vm.max_map_count=524288` y `docker compose -f lab\sonarqube\docker-compose.yml up -d` |
| *No se pudo cambiar la clave inicial de admin* | Ya la cambió antes: `$env:SONAR_ADMIN_CLAVE = '<clave>'` y repita el script |
| El stage SonarQube dice *Sin SONAR_URL o SONAR_TOKEN* | El grupo no se llama `sonarqube`, falta el *Permit* o la variable tiene otro nombre |
| *Connection refused* hacia SonarQube desde el pipeline | Use `http://host.docker.internal:9000` (no `localhost`) y recree el agente (paso 0.2) |
| *SonarQube respondió 403* en el quality gate | El token no corresponde al proyecto `SONAR_PROYECTO`. Genere otro con el script |
| Pocos issues importados y el resumen dice *descartados* | Hallazgos sin archivo en el repo (por ejemplo, paquetes del sistema base de una imagen con severidad media). Es esperado: van al Dockerfile solo los críticos y altos |
| `terraform plan`: *image not found andes-web:latest* | Falta `docker compose -p andes build` en la raíz del repo |
| `Error: ... pipe/docker_engine` | Docker Desktop no está abierto, o lo ejecuta desde WSL: en ese caso ponga `docker_host = "unix:///var/run/docker.sock"` en `terraform.tfvars` |
| *Conflict. The container name "/tf-…" is already in use* | Hay contenedores de otro estado (local o del pipeline): `terraform destroy` en el otro lado o `docker rm -f` de los `tf-*` |
| El pod del DaemonSet sigue corriendo después de A4 | Las etiquetas de Pod Security solo afectan a pods **nuevos**: borre el pod para que se intente crear de nuevo |
