# Laboratorio de la sesión 6 · introducción a la infraestructura como código

(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026 · viernes 27 de noviembre · 15:00 a 17:00 (Lima)

Hoy describimos Andes Market como código con **Terraform** y lo desplegamos sobre el Docker Desktop de su equipo,
sin costo de nube. Practicamos los cuatro conceptos que hay que dominar (estado, idempotencia, drift y plan) y
llevamos el despliegue al pipeline, con aprobación.

| Paso | Qué | Tiempo |
|---|---|---|
| B1 | Primer despliegue: init, plan, apply | 15 min |
| B2 | Idempotencia | 5 min |
| B3 | Un cambio declarado en el código | 10 min |
| B4 | Drift | 10 min |
| B5 | El estado | 10 min |
| B6 | Plan y apply desde el pipeline | 20 min |
| B7 | Cambio de infraestructura por PR | 5 min (o tarea) |

> **Advertencia.** Andes Market es vulnerable a propósito. Todo corre en su equipo.

**Antes de empezar**

- Todos los comandos son de **PowerShell**, en Windows con **Docker Desktop** abierto, desde la **raíz del
  repositorio**. Requiere **Terraform CLI** (`terraform -version`).
- `git pull` en `main`.
- **Tarea previa (20 min de espera):** construya las imágenes antes de la clase:
  `docker compose -p andes build`. Si ya las construyó en la sesión 5, no hace falta.
- Libere memoria: `kind delete cluster --name andes-lab` y `docker compose -p andes down`. SonarQube puede quedar
  detenido: hoy no se usa.

## Laboratorio 6 · Andes Market con Terraform (75 min)

En `iac\terraform-docker\` está Andes Market descrito en Terraform: la red, SQL Server, la carga inicial de la base y
siete servicios, sobre el Docker Desktop de su equipo y sin costo de nube. Usa las imágenes que construye
`docker compose -p andes build`.

### B1 · Primer despliegue (15 min)

```powershell
docker compose -p andes build                   # solo si no hizo la tarea previa (10 a 20 min)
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
hoy ese archivo (`Get-ChildItem terraform.tfstate`) y quién podría leerlo: es el punto de partida de la sesión 7.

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

### Entregable

- Captura de `terraform plan` en B3 y en B4.
- Respuestas de B2 y B5.
- Ejecución del pipeline con el plan y la aprobación (B6).

---

## Limpieza (al final o si le falta memoria)

Desde la raíz del repositorio:

```powershell
Push-Location iac\terraform-docker; terraform destroy; Pop-Location     # Andes Market de Terraform (local)
docker compose -p andes down                                            # Andes Market de docker compose
```

Para borrar lo que desplegó el pipeline: ejecútelo con *Acción = destruir*.

## Problemas frecuentes

| Síntoma | Causa y solución |
|---|---|
| *...no se puede cargar porque la ejecución de scripts está deshabilitada* | `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass` y repita |
| `terraform plan`: *image not found andes-web:latest* | Falta `docker compose -p andes build` en la raíz del repo |
| `Error: ... pipe/docker_engine` | Docker Desktop no está abierto, o lo ejecuta desde WSL: en ese caso ponga `docker_host = "unix:///var/run/docker.sock"` en `terraform.tfvars` |
| *Conflict. The container name "/tf-…" is already in use* | Hay contenedores de otro estado (local o del pipeline): `terraform destroy` en el otro lado o `docker rm -f` de los `tf-*` |
