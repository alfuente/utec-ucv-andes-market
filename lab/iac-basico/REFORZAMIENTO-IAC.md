# Guía de reforzamiento · Infraestructura como código desde cero

(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026 · lectura previa a la clase de infraestructura como código

Esta guía es para llegar a la clase entendiendo **qué es la infraestructura como código (IaC), cómo trabaja
Terraform y cómo se lee un plan**. No hace falta experiencia previa. Lectura: 30 minutos. Práctica: 20 minutos, en su
computador y sin costo de nube.

Al terminar debería poder explicar con sus palabras qué son el **estado**, la **idempotencia**, el **drift** y el
**plan**, y leer la salida de `terraform plan`.

---

## 1. El problema que resuelve

Piense en cómo se crea hoy un servidor, una base de datos o una red en muchas organizaciones: alguien entra al
portal de la nube, hace 40 clics y anota (con suerte) lo que hizo. Eso trae problemas conocidos:

- **No se puede repetir igual.** El ambiente de pruebas y el de producción terminan siendo distintos.
- **No se sabe quién cambió qué.** Un puerto abierto «por un rato» queda abierto para siempre.
- **No se puede revisar antes.** Nadie ve el error hasta que ya está en producción.
- **No escala.** Crear 20 ambientes iguales a mano es lento y propenso a errores.

**Infraestructura como código** significa describir esa infraestructura en **archivos de texto** que se guardan en
git. Con eso la infraestructura gana lo mismo que el código de la aplicación: historial, **revisión por pull
request**, pruebas automáticas y, para este curso lo más importante, **análisis de seguridad antes de crearla**.

---

## 2. Declarativo: la misma idea de Kubernetes

Si leyó la guía de Kubernetes, ya conoce la idea central: **usted declara cómo quiere que esté el sistema, y la
herramienta calcula qué hacer para llegar ahí**.

| Imperativo (un script) | Declarativo (Terraform) |
|---|---|
| «Ejecuta `docker run` con estos datos» | «Quiero que exista un contenedor con estos datos» |
| Si lo ejecuta dos veces, crea dos contenedores (o falla) | Si lo aplica dos veces, la segunda no hace nada |
| Para cambiar algo, escribe otro script | Para cambiar algo, cambia la descripción |
| No sabe qué hay hoy | Compara lo que hay con lo que usted pidió |

---

## 3. Las piezas de Terraform

Terraform es la herramienta de IaC más usada. Se escribe en un lenguaje llamado **HCL**, en archivos `.tf`. Este es
el archivo de la práctica (`main.tf`), comentado. En clase le agregaremos una variable con una clave, para ver qué
pasa con los secretos:

```hcl
terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"     # PROVEEDOR: el traductor entre Terraform y Docker
      version = "~> 3.6"                 # versión fijada: un cambio de proveedor se revisa
    }
  }
}

provider "docker" {
  host = "npipe:////./pipe/docker_engine"   # cómo hablar con Docker Desktop en Windows
}

variable "puerto" {                      # VARIABLE: un valor que se puede cambiar sin tocar el resto
  type    = number
  default = 8081
}

resource "docker_image" "nginx" {        # RECURSO: algo que debe existir (tipo "docker_image", nombre "nginx")
  name         = "nginx:1.27-alpine"
  keep_locally = true
}

resource "docker_container" "web" {      # otro RECURSO: el contenedor
  name  = "curso-web"
  image = docker_image.nginx.image_id   # REFERENCIA al recurso anterior: Terraform sabe el orden
  ports {
    internal = 80
    external = var.puerto               # usa la variable
  }
}

output "url" {                           # SALIDA: un dato que Terraform muestra al final
  value = "http://localhost:${var.puerto}"
}
```

| Pieza | Qué es | En la nube sería… |
|---|---|---|
| **Proveedor** (*provider*) | El complemento que sabe hablar con una plataforma | `azurerm` para Azure, `aws` para AWS |
| **Recurso** (*resource*) | Algo que debe existir | Una red, una máquina virtual, una base de datos |
| **Variable** | Un valor que cambia entre ambientes | El tamaño de la máquina en pruebas y en producción |
| **Salida** (*output*) | Un dato útil después de crear | La IP pública o la URL |
| **Estado** (*state*) | El registro de lo que Terraform creó | Un archivo `terraform.tfstate` |
| **Módulo** | Un grupo de recursos reutilizable | «Una red estándar de la empresa» |

---

## 4. El ciclo de trabajo

| Comando | Qué hace | Cuándo |
|---|---|---|
| `terraform init` | Descarga los proveedores y prepara la carpeta | Una vez, o al cambiar de proveedor |
| `terraform plan` | **Calcula** qué cambiaría, sin tocar nada | Siempre antes de aplicar; es lo que se revisa en el PR |
| `terraform apply` | Muestra el plan, pide `yes` y lo ejecuta | Para crear o cambiar |
| `terraform destroy` | Borra todo lo que este código creó | Al terminar el laboratorio |

### Cómo se lee un plan

```
  # docker_container.web will be created
  + resource "docker_container" "web" {
      + name  = "curso-web"
      ...
Plan: 2 to add, 0 to change, 0 to destroy.
```

| Símbolo | Significa | ¿Hay que mirarlo con cuidado? |
|---|---|---|
| `+` | Se crea | Revise qué se crea y con qué configuración |
| `~` | Se cambia sin recrear | Revise qué atributo cambia |
| `-` | Se destruye | **Sí.** ¿Era intencional? ¿Tiene datos? |
| `-/+` | Se destruye y se vuelve a crear (*forces replacement*) | **Sí.** Una base de datos recreada pierde sus datos |

La última línea (`Plan: X to add, Y to change, Z to destroy`) es lo primero que se lee en una revisión.

---

## 5. Los cuatro conceptos que hay que dominar

**Estado.** Terraform guarda en `terraform.tfstate` la lista de lo que creó y cómo quedó. Así sabe que el
contenedor `curso-web` es «suyo» y puede compararlo con el código. Sin el estado, Terraform no sabría qué existe.

**Idempotencia.** Aplicar el mismo código dos veces deja el sistema igual. La segunda vez Terraform dice
*No changes*. Un script con `docker run` haría otra cosa la segunda vez.

**Drift (deriva).** Cuando alguien cambia la infraestructura **por fuera** del código (un clic en el portal, un
`docker rm`), el mundo real ya no coincide con el código. `terraform plan` lo descubre y propone volver a lo
declarado. En seguridad, el drift es una señal de alerta: ¿quién cambió eso y por qué?

**Plan.** La vista previa de los cambios. Es el punto de control: se revisa en el PR, lo puede aprobar otra persona
y se puede analizar con herramientas antes de ejecutar nada.

---

## 6. El estado es un dato sensible

El archivo de estado contiene **todos los atributos** de lo que se creó. Si un recurso tiene una contraseña (una base
de datos, por ejemplo), la contraseña queda **en texto claro** en el estado.

- **Nunca** suba `terraform.tfstate` ni `terraform.tfvars` con secretos a git (deben estar en `.gitignore`).
- En un equipo, el estado vive en un **backend remoto** (por ejemplo, una cuenta de almacenamiento de Azure) con
  **bloqueo** (para que dos personas no apliquen a la vez) y **cifrado**.
- Quien puede leer el estado puede leer los secretos: el acceso al backend se controla como el de una bóveda.

---

## 7. IaC y seguridad: por qué está en este curso

La mayoría de los incidentes en la nube no vienen de un ataque sofisticado sino de una **mala configuración**: un
almacenamiento público, un puerto de administración abierto a internet, un disco sin cifrar, un registro de
auditoría apagado. Si la infraestructura es código, esos errores **se pueden encontrar antes de crearla**.

| Mala configuración | Cómo se ve en Terraform | Quién la detecta |
|---|---|---|
| Puerto SSH o RDP abierto a todo internet | `source_address_prefix = "*"` en una regla de red | Checkov, Trivy |
| Almacenamiento con acceso público | `allow_nested_items_to_be_public = true` | Checkov, Trivy |
| Disco o base de datos sin cifrar | Falta el bloque de cifrado | Checkov, Trivy |
| Contraseña escrita en el código | `admin_password = "Clave123"` | Gitleaks, Checkov |

**Checkov** es el analizador que usaremos en clase: lee los archivos `.tf` (y también Dockerfile y manifiestos de
Kubernetes) y marca cada problema con un código, por ejemplo `CKV_AZURE_…`. Es la **capa 7** del pipeline del curso.
Además, una organización puede escribir **sus propias reglas** («todo recurso debe tener la etiqueta `responsable`»):
eso se llama **política como código**.

Es lo mismo que vio en Kubernetes: el YAML de un pod privilegiado y el HCL de un puerto abierto son dos formas de la
misma idea, **configuración insegura escrita en un archivo, que se puede revisar antes de desplegar**.

---

## 8. Terraform y otras herramientas

| Herramienta | Para qué | Nota |
|---|---|---|
| **Terraform / OpenTofu** | Crear infraestructura en cualquier nube | OpenTofu es la versión abierta y compatible |
| **Bicep / ARM** | Crear infraestructura solo en Azure | Nativo de Microsoft |
| **CloudFormation** | Crear infraestructura solo en AWS | Nativo de AWS |
| **Pulumi** | Lo mismo que Terraform, con lenguajes de programación | C#, Python, TypeScript |
| **Ansible** | **Configurar** lo que ya existe (instalar, ajustar) | Complementa, no reemplaza, a Terraform |
| **Manifiestos de Kubernetes** | Describir lo que corre **dentro** del clúster | También es IaC |

---

## 9. Práctica (20 minutos)

**Requisitos:** Docker Desktop abierto y Terraform instalado. Para instalarlo, en PowerShell:
`winget install Hashicorp.Terraform`, cierre la ventana, abra otra y compruebe con `terraform -version`.

Descomprima la carpeta `iac-basico` (viene en el zip de la clase) y, en PowerShell, desde esa carpeta:

**1 · Crear (5 min)**

```powershell
terraform init
terraform plan
terraform apply          # escriba yes
```

Abra `http://localhost:8081`: es la página de bienvenida de nginx. El plan decía `2 to add`: ¿cuáles dos?

**2 · Idempotencia (2 min)**

```powershell
terraform apply
```

Debe decir *No changes*. Compare con ejecutar dos veces `docker run --name curso-web …`.

**3 · Un cambio en el código (4 min)**

Cambie `default = 8081` por `default = 8082` en `main.tf` y ejecute `terraform plan`. Busque el símbolo `-/+` y la
frase `forces replacement`: cambiar el puerto obliga a recrear el contenedor. Aplique con `terraform apply`.

**4 · Drift (4 min)**

Borre el contenedor por fuera de Terraform, como haría alguien con un clic:

```powershell
docker rm -f curso-web
terraform plan
```

Terraform detecta que falta y propone crearlo de nuevo. Aplíquelo con `terraform apply`.

**5 · El estado (3 min)**

```powershell
terraform state list
terraform show
```

Abra `terraform.tfstate` con el Bloc de notas: es JSON con todo lo que Terraform sabe. Imagine que uno de esos
recursos fuera una base de datos con contraseña.

**6 · Limpiar (2 min)**

```powershell
terraform destroy        # escriba yes
```

---

## 10. Autoevaluación

1. ¿Qué gana la infraestructura al convertirse en código?
2. ¿Qué diferencia hay entre `terraform plan` y `terraform apply`?
3. ¿Qué significa `-/+` en un plan y por qué hay que mirarlo con cuidado?
4. Si aplica el mismo código dos veces, ¿qué debería pasar? ¿Cómo se llama esa propiedad?
5. Alguien abrió un puerto desde el portal de la nube. ¿Cómo se llama eso y cómo lo descubre Terraform?
6. ¿Por qué el archivo de estado es sensible?
7. ¿Dónde debería vivir el estado en un equipo de trabajo?
8. ¿Qué hace Checkov y en qué momento del flujo conviene ejecutarlo?
9. ¿Qué diferencia hay entre Terraform y Ansible?
10. ¿Qué tienen en común un manifiesto de Kubernetes y un archivo de Terraform, desde el punto de vista de la
    seguridad?

**Respuestas.** (1) Historial, revisión por PR, repetibilidad y análisis antes de crear. (2) `plan` calcula y muestra
sin cambiar nada; `apply` ejecuta los cambios. (3) Que el recurso se destruye y se crea de nuevo: puede perder datos o
quedar fuera de servicio. (4) Nada: *No changes*. Idempotencia. (5) Drift; lo descubre `terraform plan` al comparar
el estado y la realidad con el código. (6) Porque guarda todos los atributos, incluidas las contraseñas, en texto
claro. (7) En un backend remoto con bloqueo y cifrado, con acceso controlado. (8) Analiza el código de
infraestructura en busca de malas configuraciones; conviene en el PR, antes del `apply`. (9) Terraform crea la
infraestructura; Ansible configura lo que ya existe. (10) Ambos describen configuración que puede ser insegura y que se
puede analizar antes de desplegar.

---

## Glosario

| Término | Significado |
|---|---|
| IaC | Infraestructura como código: describir la infraestructura en archivos versionados |
| HCL | El lenguaje de los archivos `.tf` de Terraform |
| Proveedor | Complemento que conecta Terraform con una plataforma (Azure, AWS, Docker…) |
| Recurso | Un elemento de infraestructura que debe existir |
| Estado | Registro de lo que Terraform creó (`terraform.tfstate`) |
| Backend | Dónde se guarda el estado (local o remoto) |
| Plan | Vista previa de los cambios |
| Idempotencia | Aplicar dos veces deja todo igual |
| Drift | Diferencia entre lo declarado y lo que realmente existe |
| Mala configuración | Un ajuste inseguro: puerto abierto, almacenamiento público, sin cifrado |
| Política como código | Reglas de la organización escritas para que una herramienta las verifique |
