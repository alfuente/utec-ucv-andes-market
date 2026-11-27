# Laboratorio de la sesión 6 · Kubernetes en detalle y su seguridad · Guestbook

(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026 · viernes 27 de noviembre · 15:00 a 16:45 (Lima)

Hoy no usamos Andes Market. Usamos **Guestbook**, el ejemplo oficial de Kubernetes: un libro de visitas con una
página web y una base de datos Redis. Tiene solo tres piezas, así que se puede ver completo. Primero entendemos cómo
funciona en Kubernetes y después lo miramos como lo miraría un atacante, con cuatro pares **ataque → defensa**.

```
 Navegador ──► port-forward ──► [ frontend ×3 ]  PHP + Apache, puerto 80
                                   │ escribe        │ lee
                                   ▼                ▼
                           [ redis-leader ×1 ] ──► [ redis-follower ×2 ]
                                         (replicación)
```

| Paso | Qué | Tiempo |
|---|---|---|
| K1 | Desplegar y reconocer las piezas | 10 min |
| K2 | Autorreparación, escala y dónde vive el estado | 10 min |
| K3 | Cómo se encuentran: Services y DNS | 10 min |
| K4 | Movimiento lateral → NetworkPolicy | 12 min |
| K5 | Permisos de más → cuentas de servicio y RBAC | 12 min |
| K6 | Pod privilegiado → Pod Security Standards y securityContext | 12 min |
| K7 | Los mismos problemas, encontrados por las herramientas del pipeline | Tarea, después de clase |

> **Advertencia.** Los «ataques» de hoy se hacen solo en el clúster kind de su computador. No los repita en un
> clúster de la UCV ni de su trabajo.

**Antes de la clase (tarea previa, 20 min)**

1. Lea la **Guía de reforzamiento de Kubernetes**. El laboratorio supone que conoce Pod, Deployment, Service y
   namespace.
2. Abra Docker Desktop (con al menos 6 GB de memoria en *Settings → Resources*) y apague lo que no use:
   `kind delete cluster --name andes-lab` y `docker compose -p andes down`.
3. Descomprima `Laboratorio_sesion_6_Kubernetes_archivos.zip` en una carpeta, por ejemplo `C:\curso\guestbook`, y en
   PowerShell:

   ```powershell
   cd C:\curso\guestbook
   Get-ChildItem -Recurse -File | Unblock-File
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
   .\levantar.ps1
   ```

   El script crea el clúster kind `guestbook`, descarga las tres imágenes y despliega la aplicación. Si termina con
   **Listo**, está preparado para la clase.

Todos los comandos son de **PowerShell**, desde la carpeta del laboratorio.

---

## K1 · Desplegar y reconocer las piezas (10 min)

1. Si no hizo la tarea previa: `.\levantar.ps1` (de 5 a 10 minutos).
2. En **otra** ventana de PowerShell, deje corriendo:

   ```powershell
   kubectl -n guestbook port-forward svc/frontend 8080:80
   ```

3. Abra `http://localhost:8080` y escriba dos mensajes.
4. Vuelva a la primera ventana:

   ```powershell
   kubectl -n guestbook get deployments
   kubectl -n guestbook get pods -o wide
   kubectl -n guestbook get services
   ```

| Debe ver | Qué es |
|---|---|
| 3 Deployments: `frontend`, `redis-leader`, `redis-follower` | La **orden**: «quiero N copias de este contenedor, siempre» |
| 6 pods: 3 `frontend-…`, 1 `redis-leader-…`, 2 `redis-follower-…` | Las **copias que corren**. Cada una tiene su propia IP (columna `IP`) |
| 3 Services con `CLUSTER-IP` | Un **nombre y una IP fijos** delante de pods que cambian |

**Responda:** ¿por qué los nombres de los pods terminan en letras al azar y los de los Services no?

## K2 · Autorreparación, escala y dónde vive el estado (10 min)

1. Borre un pod del frontend y mire qué pasa (`Ctrl+C` para salir de `-w`):

   ```powershell
   kubectl -n guestbook get pods -l tier=frontend
   kubectl -n guestbook delete pod <nombre-de-uno-de-los-pods-frontend>
   kubectl -n guestbook get pods -l tier=frontend -w
   ```

   Aparece un pod nuevo, con otro nombre y otra IP. Recargue la página: los mensajes siguen ahí.

2. Escale el frontend a 5 copias y vuelva a 3:

   ```powershell
   kubectl -n guestbook scale deployment frontend --replicas=5
   kubectl -n guestbook get pods -l tier=frontend
   kubectl -n guestbook scale deployment frontend --replicas=3
   ```

3. Ahora borre el pod de **Redis líder** y recargue la página después de 20 segundos:

   ```powershell
   kubectl -n guestbook delete pod -l role=leader
   ```

**Responda:** ¿por qué al borrar un frontend no se perdió nada y al borrar el líder sí? ¿Qué le falta al líder para
no perder los datos? (Pista: el contenedor se recrea desde la imagen, vacío.)

## K3 · Cómo se encuentran: Services y DNS (10 min)

El frontend no conoce IP: pide `redis-leader` y `redis-follower` por nombre.

```powershell
kubectl -n guestbook get services
kubectl -n guestbook get endpoints redis-follower
kubectl -n guestbook run dns --rm --attach --restart=Never --image=docker.io/redis:6.0.5 -- getent hosts redis-leader redis-follower
```

- `getent` devuelve la `CLUSTER-IP` de cada Service: el DNS del clúster traduce el nombre.
- `endpoints` muestra las IP de los **pods** que hay detrás del Service `redis-follower`. Compárelas con
  `kubectl -n guestbook get pods -o wide`.

Mire también los registros y los eventos de un pod:

```powershell
kubectl -n guestbook logs deployment/frontend --tail=5
kubectl -n guestbook describe pod -l role=leader
```

**Responda:** si escala `redis-follower` a 3, ¿qué cambia en `endpoints` y qué cambia en el frontend?

---

## Ahora, como atacante

Suponga que alguien encontró una falla en el código PHP del frontend y ejecuta comandos dentro de ese pod (o dentro
de cualquier otro pod del clúster). Es el supuesto **«ya entraron»**. ¿Hasta dónde puede llegar?

## K4 · Movimiento lateral → NetworkPolicy (12 min)

**Ataque.** Un pod cualquiera se conecta directo a Redis, sin pasar por la página:

```powershell
kubectl -n guestbook run atacante --rm --attach --restart=Never --image=docker.io/redis:6.0.5 -- redis-cli -h redis-leader KEYS '*'
kubectl -n guestbook run atacante --rm --attach --restart=Never --image=docker.io/redis:6.0.5 -- redis-cli -h redis-leader GET guestbook
kubectl -n guestbook run atacante --rm --attach --restart=Never --image=docker.io/redis:6.0.5 -- redis-cli -h redis-leader SET guestbook "Libro alterado por el atacante"
```

`KEYS '*'` muestra la única clave que usa la aplicación: `guestbook`, donde guarda todos los mensajes en un solo
texto separado por comas (por ejemplo `,hola,segundo mensaje`). Ojo: es `redis-cli`, con guion. El aviso
«All commands and output from this session will be recorded…» es normal en kubectl 1.34 y no indica un error.
Recargue la página: muestra el texto del atacante. En Kubernetes, **por defecto todos los pods pueden hablar con
todos los pods**, y este Redis no pide contraseña.

**Defensa.** Abra `3-seguro\networkpolicies.yaml` y lea las cuatro reglas: negar todo lo entrante y permitir solo
lo que la aplicación usa.

```powershell
kubectl apply -f 3-seguro\networkpolicies.yaml
kubectl -n guestbook get networkpolicy
kubectl -n guestbook run atacante --rm --attach --restart=Never --image=docker.io/redis:6.0.5 -- timeout 5 redis-cli -h redis-leader PING
```

El atacante ya no recibe `PONG`: el comando termina por tiempo (`terminated` o `Error`). Escriba un mensaje en la
página: la aplicación sigue funcionando, porque el frontend sí está permitido.

> Si el atacante **todavía** recibe `PONG`, su clúster no aplica NetworkPolicy (kind anterior a 0.24 o el
> Kubernetes integrado de Docker Desktop). Las reglas existen, pero nadie las hace cumplir: ¡aprendizaje
> importante! Avise al docente.

**Y la aplicación misma:**

```powershell
Invoke-RestMethod "http://localhost:8080/guestbook.php?cmd=set&value=sin-autenticacion"
```

También funciona. **Responda:** ¿por qué la NetworkPolicy no protege de esto? ¿Qué capa del pipeline lo
encontraría?

## K5 · Permisos de más → cuentas de servicio y RBAC (12 min)

Cada pod recibe un **token** de una cuenta de servicio, con el que puede llamar a la API de Kubernetes. Simulemos un
error común: un permiso «temporal» que nadie quitó.

**Ataque.**

```powershell
kubectl apply -f 2-ataques\rolebinding-excesivo.yaml
kubectl -n guestbook exec deployment/frontend -- ls /var/run/secrets/kubernetes.io/serviceaccount
kubectl auth can-i --list -n guestbook --as=system:serviceaccount:guestbook:default
kubectl auth can-i get secrets -n guestbook --as=system:serviceaccount:guestbook:default
kubectl auth can-i delete deployments -n guestbook --as=system:serviceaccount:guestbook:default
```

El frontend tiene un `token` montado y ese token puede leer secretos y borrar Deployments. `--as` le permite a usted
preguntar «¿qué podría hacer esa cuenta?» sin entrar al pod.

¿Qué hay en un Secret? Cree uno y léalo:

```powershell
kubectl -n guestbook create secret generic clave-demo --from-literal=clave=SuperSecreta123
$b64 = kubectl -n guestbook get secret clave-demo -o jsonpath="{.data.clave}"
$b64
[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b64))
```

Un Secret está **codificado en base64, no cifrado**: quien pueda leerlo, lo tiene. Por eso importa quién puede
leer secretos.

**Defensa.** Quitar el permiso y dar a cada componente su propia cuenta, sin token:

```powershell
kubectl delete -f 2-ataques\rolebinding-excesivo.yaml
kubectl apply -f 3-seguro\01-cuentas-de-servicio.yaml -f 3-seguro\04-frontend-endurecido.yaml
kubectl -n guestbook rollout status deployment/frontend
kubectl -n guestbook exec deployment/frontend -- ls /var/run/secrets/kubernetes.io/serviceaccount
kubectl auth can-i get secrets -n guestbook --as=system:serviceaccount:guestbook:frontend
```

Ahora `ls` responde *No such file or directory* y `can-i` responde `no`.

**Responda:** ¿qué diferencia hay entre borrar el RoleBinding y no montar el token? ¿Cuál de las dos protege
también de un error futuro?

## K6 · Pod privilegiado → Pod Security Standards y securityContext (12 min)

**Ataque.** Un pod «para depurar», privilegiado y con el disco del nodo montado:

```powershell
kubectl apply -f 2-ataques\pod-depuracion.yaml
kubectl -n guestbook wait --for=condition=Ready pod/depuracion --timeout=60s
kubectl -n guestbook exec depuracion -- ls /nodo
kubectl -n guestbook exec depuracion -- head -n 3 /nodo/etc/kubernetes/admin.conf
```

`/nodo` es el disco completo del nodo, y `admin.conf` es la credencial de **administrador del clúster**. Desde un
solo pod mal configurado, el atacante es dueño de todo.

> En el Kubernetes integrado de Docker Desktop no existe `admin.conf`; lea en su lugar
> `/nodo/etc/kubernetes/kubelet.conf` (la credencial del nodo). La idea es la misma.

**Defensa 1: que el clúster no acepte pods así.** Pod Security Standards se activa con etiquetas en el namespace:

```powershell
kubectl -n guestbook delete pod depuracion
kubectl label namespace guestbook pod-security.kubernetes.io/enforce=baseline pod-security.kubernetes.io/warn=restricted
kubectl apply -f 2-ataques\pod-depuracion.yaml
```

El último comando falla con `violates PodSecurity "baseline:latest"` y explica por qué: `privileged` y `hostPath`.

| Perfil | Qué exige | En el laboratorio |
|---|---|---|
| `privileged` | Nada | Lo que había antes |
| `baseline` | Sin privilegiados, sin acceso al host | `enforce`: rechaza el pod |
| `restricted` | Además: no root, sin capacidades, seccomp | `warn`: solo avisa |

**Defensa 2: que nuestros pods cumplan `restricted`.** Lea `3-seguro\02-redis-leader-endurecido.yaml` (bloques
`securityContext`) y aplíquelo; después aplique los seguidores:

```powershell
kubectl apply -f 3-seguro\02-redis-leader-endurecido.yaml
kubectl -n guestbook rollout status deployment/redis-leader
kubectl -n guestbook exec deployment/redis-leader -- id
kubectl apply -f 3-seguro\03-redis-follower-endurecido.yaml
```

El líder se aplica **sin avisos** y corre como `uid=999(redis)`. Los seguidores muestran avisos de `restricted`:
su imagen arranca como root y eso no se arregla con YAML, sino reconstruyendo la imagen (como el Dockerfile de la
sesión 5).

**Responda:** ¿por qué conviene empezar con `warn` y no con `enforce=restricted` en un clúster que ya tiene
aplicaciones corriendo?

## K7 · Los mismos problemas, encontrados por las herramientas del pipeline (tarea, 10 min)

Trivy (capa 5 del pipeline) revisa los manifiestos sin desplegarlos. Compare la versión original con la segura:

```powershell
docker run --rm -v "${PWD}:/src" aquasec/trivy:0.76.0 config --severity HIGH,CRITICAL /src/1-original
docker run --rm -v "${PWD}:/src" aquasec/trivy:0.76.0 config --severity HIGH,CRITICAL /src/2-ataques
docker run --rm -v "${PWD}:/src" aquasec/trivy:0.76.0 config --severity HIGH,CRITICAL /src/3-seguro
```

**Responda:** ¿cuáles de los cuatro ataques de hoy habría detectado Trivy **antes** de desplegar? ¿Cuál no? (Pista:
la NetworkPolicy es algo que **falta**, y el permiso excesivo depende de un RoleBinding.)

---

## Resumen: ataque, defensa y quién lo detecta antes

| Ataque | Defensa en Kubernetes | Quién lo detecta antes de desplegar |
|---|---|---|
| Un pod habla con Redis directamente | NetworkPolicy: negar todo y permitir lo necesario | Kubescape (control «sin NetworkPolicy») |
| El token del pod puede leer secretos | Cuenta de servicio propia, sin token, RBAC mínimo | Kubescape (token montado automáticamente, roles amplios) |
| Pod privilegiado con el disco del nodo | Pod Security Standards (`enforce=baseline`) | Trivy, Kubescape, Checkov |
| Contenedor como root | `securityContext` y una imagen que no use root | Trivy y Hadolint (Dockerfile) |
| La página escribe sin autenticación | Código de la aplicación | DAST (ZAP) y revisión de código |

**Para su modelo de amenazas (E2).** Los ataques de hoy son STRIDE: *Tampering* (K4), *Information disclosure* (K5)
y *Elevation of privilege* (K6). Hágase las mismas preguntas sobre su módulo: ¿qué pasa si entran a un pod?, ¿con qué
otros pods puede hablar?, ¿qué permisos tiene su token?

## Al terminar

```powershell
.\levantar.ps1 -Reiniciar     # vuelve a la versión original, para repetir el laboratorio
.\levantar.ps1 -Borrar        # borra el clúster y libera memoria
```

## Problemas frecuentes

| Síntoma | Solución |
|---|---|
| «… no se puede cargar porque la ejecución de scripts está deshabilitada» | `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass` y `Unblock-File` (tarea previa) |
| `kubectl` o `kind` «no se reconoce» en la otra ventana | El script los deja en `$HOME\.local\bin`. En esa ventana: `$env:PATH = "$HOME\.local\bin;$env:PATH"` |
| Un pod queda en `ImagePullBackOff` | No descargó la imagen. Ejecute de nuevo `.\levantar.ps1` (las descarga y las copia al nodo) |
| La página no abre en `localhost:8080` | La ventana del `port-forward` se cerró o se cortó: ejecútelo de nuevo. Después de K5 y K6 los pods se recrean y el `port-forward` debe reiniciarse |
| `run atacante` dice «pods "atacante" already exists» | `kubectl -n guestbook delete pod atacante` y repita |
| `Error from server (Forbidden) … violates PodSecurity` al usar `run` después de K6 | Es lo esperado si el pod no cumple `baseline`. Los comandos `run` de K3 y K4 sí cumplen |
| La página quedó vacía | Normal después de reiniciar el líder: Redis guarda en memoria y en un disco temporal |
| El equipo está lento | Docker Desktop necesita unos 6 GB libres. Apague SonarQube y el clúster `andes-lab` |
