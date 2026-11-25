# Laboratorio de la sesión 7 · Infraestructura como código: de cero a Checkov

(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026 · lunes 30 de noviembre · 17:00 a 19:00 (Lima)

Hoy usamos archivos pequeños, no Andes Market. En la **parte A** describimos un servidor web como código con
Terraform y vemos plan, idempotencia, drift y estado. En la **parte B** revisamos con **Checkov** una nube mal
configurada **antes** de desplegarla, la corregimos y escribimos una regla propia.

| Paso | Qué | Tiempo |
|---|---|---|
| T1 | Crear: init, plan y apply | 8 min |
| T2 | Idempotencia | 3 min |
| T3 | Un cambio en el código | 6 min |
| T4 | Drift: alguien cambió algo a mano | 5 min |
| T5 | El estado guarda secretos | 8 min |
| S1 | Checkov sobre una nube mal configurada | 12 min |
| S2 | Corregir antes de desplegar | 15 min |
| S3 | Una política propia | 8 min |
| S4 | Excepción justificada | 5 min |

> **Advertencia.** La carpeta `nube` describe recursos de Azure con malas configuraciones a propósito. **No se
> despliega**: solo se analiza. No ejecute `terraform apply` en esa carpeta.

**Antes de la clase (tarea previa, 20 min)**

1. Lea la **Guía de reforzamiento de infraestructura como código**.
2. Instale Terraform: `winget install Hashicorp.Terraform`, cierre PowerShell, abra otra ventana y compruebe con
   `terraform -version`.
3. Con Docker Desktop abierto, descargue las imágenes: `docker pull nginx:1.27-alpine` y
   `docker pull bridgecrew/checkov:3.3.29`.
4. Descomprima `Laboratorio_sesion_7_IaC_archivos.zip` en una carpeta, por ejemplo `C:\curso\iac`. Debe tener las
   carpetas `iac-basico`, `nube` y `politicas`.

Todos los comandos son de **PowerShell**.

---

## Parte A · Terraform en 30 minutos

```powershell
cd C:\curso\iac\iac-basico
```

### T1 · Crear (8 min)

```powershell
terraform init
terraform plan
terraform apply
```

`apply` muestra el plan otra vez y pide `yes`. Abra `http://localhost:8081`: es nginx.

**Responda:** el plan decía `2 to add`. ¿Cuáles son los dos recursos? ¿Por qué Terraform creó primero la imagen?

### T2 · Idempotencia (3 min)

```powershell
terraform apply
```

Debe decir **No changes**. Un script con `docker run` habría fallado o creado otro contenedor.

### T3 · Un cambio en el código (6 min)

En `main.tf`, cambie `default = 8081` por `default = 8082` y ejecute:

```powershell
terraform plan
```

Busque `-/+` y `# forces replacement`. Cambiar el puerto **recrea** el contenedor. Aplique con `terraform apply` y
abra `http://localhost:8082`.

**Responda:** si el recurso fuera una base de datos, ¿qué le preocuparía de un `-/+`?

### T4 · Drift (5 min)

Alguien «arregla algo» por fuera del código:

```powershell
docker rm -f curso-web
terraform plan
```

El plan propone crear el contenedor otra vez: Terraform comparó el código con la realidad. Aplique con
`terraform apply`.

### T5 · El estado guarda secretos (8 min)

`main.tf` tiene una variable `clave_admin` marcada como `sensitive`. En el plan aparece como `(sensitive value)`.
Ahora busque esa clave en el archivo de estado y en el contenedor:

```powershell
Select-String -Path terraform.tfstate -Pattern "CLAVE_ADMIN"
docker inspect curso-web --format "{{.Config.Env}}"
```

La clave está **en texto claro** en `terraform.tfstate`. `sensitive` solo la oculta en la pantalla.

**Responda:** ¿dónde debería vivir el estado en un equipo real y quién debería poder leerlo? ¿Por qué
`terraform.tfstate` nunca va a git?

No destruya todavía: lo usamos en S3.

---

## Parte B · Revisar antes de desplegar

Vuelva a la carpeta principal y defina esta función (dura mientras la ventana esté abierta):

```powershell
cd C:\curso\iac
function checkov { docker run --rm -v "${PWD}:/src" -w /src bridgecrew/checkov:3.3.29 --compact --quiet @args }
```

### S1 · Checkov sobre una nube mal configurada (12 min)

Abra `nube\main.tf` y lea los comentarios: es la nube de una tienda, con cuatro partes (almacenamiento, red, base de
datos y bóveda). Después:

```powershell
checkov -d nube
(checkov -d nube | Select-String "FAILED for resource").Count
```

Cada hallazgo tiene un código (`CKV_AZURE_…`), un nombre y el recurso afectado. Complete:

| Parte | Hallazgos de Checkov (código y nombre corto) | ¿Cuál corregiría primero y por qué? |
|---|---|---|
| 1 · Almacenamiento | | |
| 2 · Red | | |
| 3 · Base de datos | | |
| 4 · Bóveda | | |

Total de checks fallidos: **____**

**Responda:** ¿Checkov marcó la clave de SQL escrita en el código? ¿Qué herramienta del pipeline la habría
encontrado seguro?

### S2 · Corregir antes de desplegar (15 min)

Corrija en `nube\main.tf` **al menos cinco** de estos problemas:

1. Almacenamiento: `min_tls_version = "TLS1_2"`, `enable_https_traffic_only = true` y
   `allow_nested_items_to_be_public = false`.
2. Contenedor `boletas`: `container_access_type = "private"`.
3. Red: SSH solo desde una IP conocida (`source_address_prefix = "200.48.10.25/32"`) o borrar la regla.
4. SQL: `minimum_tls_version = "1.2"`, `public_network_access_enabled = false` y borrar la regla `todo_internet`.
5. SQL: la clave sale del código. Cree una variable sin valor por defecto:

   ```hcl
   variable "clave_sql" {
     type      = string
     sensitive = true
   }
   ```

   y use `administrator_login_password = var.clave_sql`.
6. Bóveda: `purge_protection_enabled = true` y `public_network_access_enabled = false`.

Vuelva a contar:

```powershell
(checkov -d nube | Select-String "FAILED for resource").Count
```

Antes: ____ · Después: ____

> Nada de esto se desplegó. El problema se encontró y se corrigió **en el código**, que es donde corregir cuesta
> menos. En un equipo real, esto pasa en el pull request.

### S3 · Una política propia (8 min)

Las reglas de Checkov son generales. Su organización tiene además las suyas. En `politicas` hay dos:

| Archivo | Regla |
|---|---|
| `puertos_localhost.yaml` (`CKV2_CURSO_1`) | Los contenedores publican sus puertos solo en `127.0.0.1` |
| `etiqueta_responsable.yaml` (`CKV2_CURSO_2`) | Todo grupo de recursos de Azure lleva la etiqueta `responsable` |

```powershell
checkov -d iac-basico -d nube --external-checks-dir politicas --check CKV2_CURSO_1,CKV2_CURSO_2
```

Las dos fallan. Corríjalas:

1. En `iac-basico\main.tf`, dentro de `ports { … }`, agregue `ip = "127.0.0.1"`. Su servidor web estaba abierto a
   toda la red donde está conectado su computador (la de su casa, del café o de la oficina).
2. En `nube\main.tf`, en el grupo de recursos, agregue `tags = { responsable = "su-nombre" }`.

Repita el comando: ahora deben salir `PASSED`. Para el servidor web, aplique el cambio y mire el plan:

```powershell
cd iac-basico
terraform apply
cd ..
```

**Responda:** lea `politicas\puertos_localhost.yaml`. ¿Qué significan las dos condiciones unidas por `or`?

### S4 · Excepción justificada (5 min)

A veces un hallazgo se acepta: por ejemplo, la tienda de desarrollo no necesita almacenamiento replicado en otra
región. Elija **un** hallazgo que su equipo aceptaría en desarrollo y agregue la excepción **dentro** del recurso:

```hcl
resource "azurerm_storage_account" "documentos" {
  # checkov:skip=CKV_AZURE_XXX: ambiente de desarrollo sin datos reales · responsable: <nombre> · revisar: 2027-03-01
  ...
```

Vuelva a ejecutar `checkov -d nube`: el hallazgo aparece como **SKIPPED** con su motivo.

**Regla del curso:** una excepción sin motivo, sin responsable o sin fecha de revisión no se acepta en el PR.

---

## Al terminar

```powershell
cd C:\curso\iac\iac-basico
terraform destroy
```

## Para su módulo (E3 y E4)

- **E3 (jueves 3/12):** los hallazgos de IaC de su módulo, si tiene IaC, entran al tratamiento del riesgo: corregir,
  aceptar con excepción justificada o transferir.
- **E4 (domingo 6/12):** si su módulo tiene IaC, marque la **capa 7 · IaC** al ejecutar el pipeline y ajuste
  `directorios` en `seguridad-ci\pipeline.yml`.

## Problemas frecuentes

| Síntoma | Solución |
|---|---|
| `terraform` no se reconoce | Cierre PowerShell y abra otra ventana después de instalarlo. Si sigue: `winget install Hashicorp.Terraform` |
| `terraform init` no descarga el proveedor | Necesita internet. Si la red de la UCV lo bloquea, use la red de su casa o del celular |
| `Error: Cannot connect to the Docker daemon` o `npipe` | Abra Docker Desktop y espere a que diga *Engine running* |
| `port is already allocated` | Otro contenedor usa ese puerto: `docker ps` y cambie `default` por otro puerto |
| `checkov` no se reconoce | Cerró la ventana: defina de nuevo la función de la parte B |
| Checkov no encuentra archivos | Ejecútelo desde `C:\curso\iac`, la carpeta que contiene `nube` y `politicas` |
| La política propia no aparece | Falta `--external-checks-dir politicas` o el código de `--check` no coincide con el del YAML |
| Checkov no muestra severidad | Es normal sin cuenta de la plataforma comercial. Por eso el pipeline usa una lista de checks bloqueantes |
