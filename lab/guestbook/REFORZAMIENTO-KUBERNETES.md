# Guía de reforzamiento · Kubernetes desde cero

(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026 · lectura previa a la sesión 6 (viernes 27/11)

Esta guía es para llegar al viernes entendiendo **qué hace Kubernetes y cómo se lee un manifiesto**. No hace falta
haber usado Kubernetes antes: partimos de Docker, que ya conoce. Lectura: 35 minutos. Práctica opcional: 15 minutos.

Al terminar debería poder explicar con sus palabras qué es un **pod**, un **Deployment**, un **Service** y un
**namespace**, y leer el YAML del ejemplo del viernes sin perderse.

---

## 1. El problema que resuelve

Con `docker compose up` usted levanta contenedores en **una** máquina. Funciona bien hasta que aparecen preguntas
como estas:

- Si un contenedor se cae a las 3 de la mañana, ¿quién lo vuelve a levantar?
- Si necesito 3 copias de la página web para aguantar la carga, ¿cómo reparto el tráfico entre ellas?
- Si la máquina se apaga, ¿cómo muevo los contenedores a otra?
- ¿Cómo cambio a la versión nueva sin dejar la página caída?

**Kubernetes responde esas preguntas.** Es un sistema que administra contenedores en un grupo de máquinas (el
**clúster**) y los mantiene como usted dijo que debían estar.

### La idea más importante: estado deseado

Con Docker usted da **órdenes**: «levanta este contenedor». Con Kubernetes usted **declara cómo quiere que esté
el sistema**: «quiero siempre 3 copias de la página web». Kubernetes compara todo el tiempo lo que hay con lo que
usted pidió y corrige la diferencia.

> Piense en un **termostato**. Usted no enciende y apaga la calefacción: fija 21 °C y el termostato se encarga.
> Si alguien abre la ventana, el termostato reacciona solo. Si un contenedor se cae, Kubernetes levanta otro solo.

Este ciclo de «mirar, comparar, corregir» se llama **reconciliación** y explica casi todo lo que verá el viernes.

---

## 2. De Docker Compose a Kubernetes

| En Docker Compose | En Kubernetes | Comentario |
|---|---|---|
| Un `service:` del archivo | Un **Deployment** (las copias) + un **Service** (el nombre en la red) | En Kubernetes son dos objetos distintos |
| `restart: always` | Lo hace el **Deployment**, siempre | Si un pod muere, se crea otro |
| `deploy.replicas: 3` | `replicas: 3` en el Deployment | |
| El nombre del servicio como host (`redis`) | El nombre del **Service** (`redis-leader`) | Lo resuelve el DNS del clúster |
| `ports: "8080:80"` | Un Service + `kubectl port-forward` (en el laboratorio) | Publicar hacia afuera es una decisión aparte |
| `environment:` | `env:` en el contenedor, o un **ConfigMap** | |
| Contraseñas en `environment:` | Un **Secret** | Ojo: no está cifrado (sección 7) |
| `volumes:` | `emptyDir` (temporal) o **PersistentVolumeClaim** (permanente) | |
| Un proyecto de compose (`-p andes`) | Un **namespace** | Un espacio con nombre para agrupar objetos |
| `docker compose up -d` | `kubectl apply -f carpeta` | |
| `docker ps` | `kubectl get pods` | |
| `docker logs` | `kubectl logs` | |
| `docker exec` | `kubectl exec` | |

---

## 3. Las piezas

Vamos con el ejemplo del viernes, **Guestbook**: un libro de visitas con una página web en PHP que guarda los
mensajes en Redis.

```
 Navegador ──► [ frontend ×3 ]  página web (PHP, puerto 80)
                  │ escribe        │ lee
                  ▼                ▼
          [ redis-leader ×1 ] ──► [ redis-follower ×2 ]
                        (copia los datos)
```

**Clúster y nodos.** El clúster es el conjunto de máquinas. Cada máquina es un **nodo**. Una parte del clúster, el
**plano de control**, toma las decisiones (dónde corre cada cosa, qué falta) y guarda el estado deseado. En el
laboratorio el clúster tiene un solo nodo y corre dentro de Docker gracias a **kind**.

**Pod.** La unidad mínima de Kubernetes: uno o más contenedores que corren juntos y comparten una IP. En Guestbook
cada pod tiene un solo contenedor. Los pods son **desechables**: si uno muere, no se repara; se reemplaza por otro
con otro nombre y otra IP.

**Deployment.** La orden «quiero N copias de este pod, siempre». El Deployment crea un **ReplicaSet**, que es quien
cuenta las copias y crea o borra pods para llegar a N. Guestbook tiene 3 Deployments: `frontend` (3 copias),
`redis-leader` (1) y `redis-follower` (2).

**Service.** Como los pods cambian de IP, nadie debería apuntar a un pod. El Service da un **nombre y una IP fijos**
y reparte el tráfico entre los pods que tengan ciertas **etiquetas**. El frontend pide `redis-leader` y el DNS del
clúster responde con la IP del Service.

**Etiquetas (labels) y selectores.** Son el «pegamento» de Kubernetes. Los pods llevan etiquetas como
`app: redis, role: leader`. El Deployment y el Service las usan para saber **qué pods son suyos**. Si las
etiquetas no coinciden, el Service no encuentra a nadie y la aplicación falla sin un error claro.

**Namespace.** Un espacio con nombre dentro del clúster. Todo Guestbook vive en el namespace `guestbook`. Sirve para
ordenar, y también para aplicar reglas de seguridad a un grupo de objetos de una vez.

**ConfigMap y Secret.** Configuración y datos sensibles que se entregan a los pods como variables de entorno o
archivos, separados de la imagen.

**ServiceAccount.** La identidad de un pod frente a la API de Kubernetes. Cada pod recibe un **token** de su cuenta
de servicio. Lo que ese token puede hacer lo define **RBAC** (roles y permisos). Esto es clave en la sección 7.

---

## 4. Cómo se lee un manifiesto

Un manifiesto es un archivo YAML que describe un objeto. Este es el Deployment del frontend de Guestbook, comentado:

```yaml
apiVersion: apps/v1            # versión de la API para este tipo de objeto
kind: Deployment               # QUÉ objeto es
metadata:
  name: frontend               # su nombre
  namespace: guestbook         # en qué espacio vive
spec:                          # el ESTADO DESEADO
  replicas: 3                  # quiero 3 copias
  selector:
    matchLabels:               # «mis pods son los que tienen estas etiquetas»...
      app: guestbook
      tier: frontend
  template:                    # ...y así se fabrica cada pod:
    metadata:
      labels:                  # las etiquetas del pod: DEBEN coincidir con el selector
        app: guestbook
        tier: frontend
    spec:
      containers:
      - name: php-redis
        image: us-docker.pkg.dev/google-samples/containers/gke/gb-frontend:v5   # la imagen, como en Docker
        env:
        - name: GET_HOSTS_FROM
          value: "dns"         # «encuentra Redis por nombre»
        resources:
          requests: { cpu: 100m, memory: 100Mi }   # lo mínimo que necesita (100m = 0,1 núcleo)
        ports:
        - containerPort: 80
```

Y su Service:

```yaml
apiVersion: v1
kind: Service
metadata:
  name: frontend               # el nombre que se usa en la red
  namespace: guestbook
spec:
  ports:
  - port: 80                   # puerto del Service
  selector:                    # envía el tráfico a los pods con estas etiquetas
    app: guestbook
    tier: frontend
```

**Tres reglas para no perderse:**

1. Todo manifiesto tiene `apiVersion`, `kind`, `metadata` y `spec`. El `spec` es lo que usted **desea**.
2. En un Deployment, `selector.matchLabels` debe coincidir con `template.metadata.labels`.
3. El `selector` de un Service debe coincidir con las etiquetas de los pods a los que quiere llegar.

La indentación en YAML importa: dos espacios por nivel, nunca tabuladores.

---

## 5. El recorrido de un mensaje

Cuando usted escribe «Hola» en el libro de visitas:

1. El navegador llega al **Service `frontend`** (en el laboratorio, a través de `port-forward`).
2. El Service elige **uno** de los 3 pods del frontend.
3. El PHP del pod pide la dirección de `redis-leader` al **DNS del clúster** y recibe la IP del Service.
4. El **Service `redis-leader`** entrega la escritura al único pod líder.
5. Los **seguidores** copian el dato desde el líder.
6. Al recargar la página, el frontend **lee** desde `redis-follower`, que reparte entre los 2 seguidores.

Nadie usó una IP de pod. Todo fue por nombres de Services. Por eso los pods pueden morir y renacer sin que nada se
rompa.

---

## 6. Qué pasa cuando…

| Situación | Qué hace Kubernetes | Qué ve usted |
|---|---|---|
| Un pod del frontend muere | El ReplicaSet ve 2 de 3 y crea uno nuevo | Un pod con otro nombre e IP; la página sigue igual |
| Cambia `replicas: 3` a `5` | Crea 2 pods más y el Service los incluye solo | `kubectl get pods` muestra 5 |
| El pod del líder de Redis muere | Crea otro desde la imagen… **vacío** | Los mensajes se pierden: el dato estaba dentro del contenedor |
| Cambia la imagen a una versión nueva | Reemplaza los pods de a poco (*rolling update*) | La página no se cae |
| Un nodo se apaga | Recrea sus pods en otros nodos | Con un solo nodo, como en kind, no hay adónde ir |

La tercera fila es la lección del **estado**: lo que guarda datos necesita un volumen permanente
(PersistentVolumeClaim). Los pods se tratan como ganado, no como mascotas.

---

## 7. Seguridad: lo que veremos el viernes

La seguridad de Kubernetes se suele explicar en **4C**: *Cloud* (la nube o el centro de datos), *Cluster*,
*Container* y *Code*. Cada capa depende de la anterior. El viernes trabajaremos en **Cluster** y **Container**, con el
supuesto de que un atacante **ya entró a un pod** (por ejemplo, por una falla en el PHP).

| Riesgo | Por qué pasa | La defensa | Qué es la defensa |
|---|---|---|---|
| Movimiento lateral | Por defecto, **todos los pods pueden hablar con todos** | **NetworkPolicy** | Un firewall entre pods: «al Redis solo entra el frontend» |
| Robo de permisos | Cada pod recibe un **token**, y a veces ese token tiene permisos de más | **ServiceAccount + RBAC** | Una identidad por componente, con lo mínimo, y sin token si no lo necesita |
| Escape al nodo | Un pod **privilegiado** o con `hostPath` ve y cambia el nodo completo | **Pod Security Standards** | Etiquetas en el namespace que rechazan pods peligrosos (`baseline`, `restricted`) |
| Contenedor como root | La imagen corre como administrador | **securityContext** | Correr como otro usuario, sin capacidades extra, sin escalar privilegios |
| Datos sensibles expuestos | Un **Secret** está en base64, que **no es cifrado** | RBAC sobre los Secrets | Que pocos puedan leerlos |

Tres palabras que aparecerán:

- **privileged**: el contenedor tiene casi los mismos poderes que el nodo. Casi nunca se necesita.
- **hostPath**: monta una carpeta del nodo dentro del pod. Con `/`, el pod ve todo el disco del nodo.
- **root**: el usuario administrador (uid 0). Un contenedor como root que escapa, escapa como root.

Las herramientas del pipeline del curso revisan estos puntos **antes** de desplegar: **Trivy** y **Kubescape** leen
los manifiestos (capa 5) y **Hadolint** revisa los Dockerfile (capa 4).

---

## 8. kubectl en 12 comandos

| Para… | Comando |
|---|---|
| Ver los pods de un namespace | `kubectl -n guestbook get pods` |
| …con su IP y nodo | `kubectl -n guestbook get pods -o wide` |
| Ver todo lo principal | `kubectl -n guestbook get all` |
| Ver los detalles y eventos de un pod | `kubectl -n guestbook describe pod <nombre>` |
| Ver los registros de un pod | `kubectl -n guestbook logs <nombre>` (o `deployment/frontend`) |
| Ejecutar un comando dentro de un pod | `kubectl -n guestbook exec <nombre> -- ls /` |
| Aplicar manifiestos | `kubectl apply -f <archivo o carpeta>` |
| Borrar lo que describe un manifiesto | `kubectl delete -f <archivo>` |
| Cambiar la cantidad de copias | `kubectl -n guestbook scale deployment frontend --replicas=5` |
| Seguir los cambios en vivo | `kubectl -n guestbook get pods -w` (salir con `Ctrl+C`) |
| Abrir un Service en su computador | `kubectl -n guestbook port-forward svc/frontend 8080:80` |
| Preguntar qué puede hacer una cuenta | `kubectl auth can-i --list --as=system:serviceaccount:<ns>:<cuenta>` |

`-n` indica el namespace. Si lo olvida, `kubectl` busca en `default` y no encuentra nada.

---

## 9. Práctica opcional (15 minutos)

Si ya ejecutó `.\levantar.ps1` (tarea previa del laboratorio), haga esto:

```powershell
kubectl -n guestbook get all
kubectl -n guestbook describe deployment frontend
kubectl -n guestbook get pods --show-labels
kubectl -n guestbook get pods -l tier=frontend
```

1. En la salida de `describe deployment frontend`, encuentre `Replicas`, `Selector` y la imagen.
2. Con `--show-labels`, verifique que los pods del frontend tienen las etiquetas del selector.
3. Abra `1-original\02-redis-follower.yaml` y diga qué pods selecciona el Service `redis-follower`.

---

## 10. Autoevaluación

1. ¿Qué significa que Kubernetes trabaje con «estado deseado»?
2. ¿Por qué no se debe apuntar a la IP de un pod?
3. ¿Qué objeto crea los pods del frontend: el Deployment, el ReplicaSet o el Service?
4. Si el `selector` de un Service tiene un error de tipeo, ¿qué pasa?
5. ¿Por qué se pierden los mensajes al borrar el pod del líder de Redis?
6. ¿Qué diferencia hay entre `kubectl apply` y `docker compose up`?
7. Por defecto, ¿puede un pod de un namespace conectarse a un pod de otro namespace?
8. ¿Un Secret está cifrado?
9. ¿Qué es un pod privilegiado y por qué es peligroso?
10. ¿Qué capa del pipeline del curso revisa los manifiestos de Kubernetes?

**Respuestas.** (1) Usted declara cómo debe estar el sistema y Kubernetes corrige las diferencias todo el tiempo.
(2) Porque los pods son desechables y cambian de IP; se usa el Service. (3) El ReplicaSet, que crea el Deployment.
(4) El Service no encuentra pods y no entrega tráfico, sin un error evidente. (5) Porque el dato estaba dentro del
contenedor, sin volumen permanente. (6) `apply` declara un estado deseado que Kubernetes mantiene en el tiempo;
compose levanta contenedores en una máquina. (7) Sí, salvo que una NetworkPolicy lo impida. (8) No: está en base64.
(9) Un contenedor con casi todos los poderes del nodo; si alguien entra, controla el nodo. (10) La capa 5, con Trivy
y Kubescape.

---

## Para profundizar (opcional)

- Documentación oficial en español: *¿Qué es Kubernetes?* y *Conceptos* en `kubernetes.io/es/docs`.
- El tutorial de Guestbook en español de Google Cloud: «Crea una aplicación web de varios niveles con Redis y PHP»
  (`cloud.google.com/kubernetes-engine/docs/tutorials/guestbook?hl=es-419`). Usa la nube de Google; el viernes lo
  hacemos en su computador.
- *Pod Security Standards*, en `kubernetes.io/docs/concepts/security/pod-security-standards`.
