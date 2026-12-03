# Laboratorio de la sesión 8 · observabilidad para seguridad

**Viernes 4 de diciembre · 15:00 a 17:00 (Lima)** · Tema 13

Hasta ahora el pipeline buscó problemas **antes** del despliegue. Hoy miramos la aplicación **en ejecución**: sus logs
llegan a Loki, Alloy cuenta señales de ataque, Prometheus las convierte en alertas y Grafana las muestra. Después
atacamos la tienda y comprobamos qué vemos y qué no.

```
 Andes Market (proyecto andes)          Observabilidad (proyecto obs)
 ┌────────────────────────────┐         ┌───────────┐  logs   ┌──────┐
 │ identity catalog orders …  │ stdout  │   Alloy   │───────▶│ Loki │──┐
 │ gateway  web               │────────▶│ (cuenta   │         └──────┘  │   ┌─────────┐
 └────────────────────────────┘ socket  │  señales) │ métricas ┌──────────┐├──▶│ Grafana │
              ▲  /health                └───────────┘────────▶│Prometheus│┘   └─────────┘
              └──────────── blackbox exporter ◀──────────────│ + reglas │
                                                              └──────────┘
```

| Paso | Qué hace | Tiempo | En clase |
|---|---|---|---|
| 0 | Tarea previa: `preparar.ps1` descarga, construye y prueba todo | antes | **Imprescindible** |
| D1 | Levantar el stack de observabilidad | 10 min | **Obligatorio** |
| D2 | Andes Market con logs JSON y primera consulta | 10 min | **Obligatorio** |
| D3 | Atacar la tienda e investigar con LogQL | 15 min | **Obligatorio** (ataques 1, 3 y 4; el 2 y el 5, en casa) |
| D4a | Las alertas del equipo | 5 min | **Obligatorio** |
| D4b | Una alerta propia en Grafana | 10 min | La muestra el docente; usted la hace en casa |
| D5 | Lo que el log no debería guardar | 10 min | **Obligatorio** |
| D6 | Log de auditoría de Azure DevOps | 5 min | Lo muestra el docente |
| Demo | Los mismos eventos buscados en Elastic (Kibana) | 5 min | La muestra el docente; en casa: `lab\observabilidad\elastic\demo-elastic.ps1` |

**Esta sesión dura hasta las 17:35 (hora de Perú)** para incluir las demostraciones del docente, antes y después del
laboratorio:

1. **El pipeline completo**: las siete capas sobre Andes Market (secretos, SAST, dependencias, contenedores,
   Kubernetes, DAST e IaC) más SonarQube, en modo observación (`seguridad-ci/demo-completo-andes-market.yml`).
2. **Con quality gates**: la misma ejecución con el gate activo; qué capas fallan (entre ellas **Checkov** con las
   políticas propias) y un PR que no se puede completar.
3. **Snyk** (plan gratuito, solo sobre Andes Market): qué agrega una herramienta comercial frente a Trivy y Semgrep,
   y qué cuidar antes de usarla en una empresa (licencia, límites y que el código se analiza en su nube).
4. **Falco**: detección en tiempo de ejecución (una consola dentro de un contenedor, la lectura de `/etc/shadow`) y
   cómo esos eventos llegan a Loki y disparan una alerta en Prometheus, igual que los logs de la tienda.
5. **Elastic**: los mismos eventos en Kibana.

La idea que las une: el pipeline revisa **antes** de desplegar; la observabilidad y Falco vigilan **después**.

Todo se ejecuta en **PowerShell** desde la raíz del repositorio, con Docker Desktop abierto.

---

## 0 · Tarea previa (antes de la clase, 45 min). Sin esto no alcanza el tiempo

1. Lea la **Guía de reforzamiento de observabilidad** (25 min). En clase no se escriben consultas desde cero: se
   leen y se completan las que vienen en esta guía.
2. Su repo debe estar en la versión 2 del código (`lab\LABORATORIO-ALUMNOS.md`), con los archivos de la sesión 8
   copiados encima. Con Docker Desktop abierto, desde la raíz del repositorio:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\lab\observabilidad\preparar.ps1
```

El script descarga el stack (~1,2 GB), construye Andes Market (la primera vez, de 10 a 20 minutos), lo levanta,
comprueba que la tienda responde y que sus logs llegan a Loki, y lo apaga. Debe terminar en **Listo para la clase**.
Si algo sale en rojo, envíe al docente el archivo `preparar-sesion8-<fecha>.log` que deja en la raíz del repo.

Memoria: Andes Market (con SQL Server) más este stack usan unos 4 GB. El día de la clase, apague SonarQube, kind y
Headlamp si están encendidos:

```powershell
docker compose -f lab\sonarqube\docker-compose.yml stop
kind delete cluster --name andes 2>$null
```

---

## D1 · Levantar el stack de observabilidad (10 min)

```powershell
docker compose -p obs -f lab\observabilidad\docker-compose.yml up -d
docker compose -p obs -f lab\observabilidad\docker-compose.yml ps        # 5 contenedores en running
```

| Herramienta | URL | Para qué |
|---|---|---|
| Grafana | http://localhost:3000 (admin / `Observa2026!`) | Tablero *Andes Market · Seguridad* y *Explore* |
| Prometheus | http://localhost:9090/alerts | Reglas de alerta y su estado |
| Alloy | http://localhost:12345 | Grafo de la recolección: de dónde sale cada log |

Abra los archivos y ubique cada pieza del diagrama:

- `lab\observabilidad\alloy\config.alloy`: descubre contenedores, les pone las etiquetas `proyecto` y `servicio`,
  y con expresiones regulares cuenta **señales de seguridad** (logins fallidos, errores SQL, SSRF, `../`).
- `lab\observabilidad\prometheus\reglas.yml`: seis alertas escritas como código, versionadas en Git.
- `lab\observabilidad\grafana\`: fuentes de datos y tablero, también como código (*provisioning*).

**Pregunta D1.** Todos los puertos están publicados en `127.0.0.1`. ¿Qué política de la sesión 7 lo exige y qué
pasaría si Grafana quedara en `0.0.0.0` con esa contraseña?

---

## D2 · Andes Market con logs JSON (10 min)

Por defecto, ASP.NET escribe logs de texto en varias líneas y no registra cada petición. El override cambia solo
dos variables de entorno: formato JSON (un evento por línea) y el log de cada petición HTTP.

```powershell
docker compose -p andes -f docker-compose.yml -f lab\observabilidad\docker-compose.andes-logs.yml up -d
docker logs andes-identity-1 --tail 3        # ahora cada línea es un objeto JSON
```

En el tablero de Grafana, el panel *Disponibilidad* debe mostrar los ocho servicios en **OK** (puede tardar 30 s).

Vaya a **Explore**, elija la fuente **Loki** y pruebe (modo *Code*):

```logql
{proyecto="andes"}
{proyecto="andes", servicio="gateway"} |= "Request starting"
{proyecto="andes", servicio="catalog"} | json | LogLevel="Information"
```

Navegue la tienda en http://localhost:8080 (busque un producto, inicie sesión con `ana@cliente.pe` / `Ana2026!`) y
vea aparecer las peticiones.

**Pregunta D2.** Mire una línea *Request finished* del gateway. ¿Qué datos útiles para una investigación tiene?
¿Qué falta para saber **quién** hizo la petición?

---

## D3 · Atacar la tienda e investigar (15 min) · obligatorio: ataques 1, 3 y 4

```powershell
.\lab\observabilidad\simular-ataque.ps1          # ~3 minutos, cinco ataques en secuencia
```

Si PowerShell bloquea el script: `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass`.

Mientras corre, mire el tablero *Andes Market · Seguridad*. Al terminar, complete la tabla buscando en **Explore** al
menos los ataques **1, 3 y 4** (el 2 y el 5 quedan para la casa). Use el rango de tiempo con la hora de inicio que mostró el script.

| # | Ataque | Servicio donde se ve | Consulta LogQL que usó | Evidencia (una línea) | ¿Funcionó el ataque? |
|---|---|---|---|---|---|
| 1 | Fuerza bruta contra admin | | | | |
| 2 | Inyección SQL en el catálogo | | | | |
| 3 | Acceso al backoffice con `X-Rol` | | | | |
| 4 | SSRF con *probar webhook* | | | | |
| 5 | Recorrido de directorios | | | | |

Consultas de partida (complételas):

```logql
{servicio="identity"} |= "Login fallido"
{proyecto="andes", nivel="Error"} | json | line_format "{{.Category}} {{.Exception}}"
{servicio="gateway"} |= "Request finished" |= "/admin/"
{servicio="notifications"} |= "Start processing HTTP request"
{servicio="gateway"} |= "Request starting" |= "descargar"
sum by (servicio) (count_over_time({proyecto="andes"} |= "Login fallido" [1m]))
```

**Preguntas D3.**

1. En el ataque 1, ¿qué pasó en el intento 41? ¿Por qué esa línea es más importante que las 40 anteriores?
2. En el ataque 2, la carga `' UNION SELECT …` **no deja error en el log**. ¿Cómo la detectaría?
3. En el ataque 3, ¿cuál de las dos peticiones a `/admin/pedidos` es el incidente: las 403 o la 200?

---

## D4 · Alertas (15 min)

### D4a · Las alertas del equipo (5 min)

Abra http://localhost:9090/alerts (o en Grafana: *Alerting → Alert rules*, grupo administrado por la fuente de
datos *Prometheus*). Anote cuáles pasaron a **Firing** durante el ataque y cuáles no.

```powershell
Invoke-RestMethod http://localhost:9090/api/v1/alerts | ForEach-Object { $_.data.alerts } |
  Select-Object @{n='alerta';e={$_.labels.alertname}}, state, @{n='resumen';e={$_.annotations.resumen}}
```

Lea en `reglas.yml` la nota sobre `increase()`. Repita solo la fuerza bruta (`-Escenario FuerzaBruta`) y observe
cuánto tarda la alerta en encenderse y en apagarse.

### D4b · Una alerta propia en Grafana (la muestra el docente; en casa, 10 min)

El incidente del ataque 3 es la respuesta **200** del backoffice para una cliente. Ninguna regla del equipo lo
detecta. Créela en Grafana:

1. *Alerting → Alert rules → New alert rule*. Nombre: `BackofficeAccedido`.
2. Fuente **Loki**, consulta:
   ```logql
   sum(count_over_time({proyecto="andes", servicio="orders"} |= "Request finished" |= "/admin/pedidos - 200" [5m]))
   ```
3. Condición: *IS ABOVE* `0`. Carpeta *Andes Market*, grupo `seguridad`, evaluación cada `1m`, pendiente `0s`.
4. Etiqueta `severidad = alta`. Guarde.
5. Pruébela: `.\lab\observabilidad\simular-ataque.ps1 -Escenario Backoffice`.

**Pregunta D4.** La alerta que creó en la interfaz **no está en Git**. ¿Qué problema trae eso? ¿Cómo la llevaría a
`reglas.yml` o al provisioning de Grafana?

---

## D5 · Lo que el log no debería guardar (10 min) · obligatorio

Abra el panel *Logins fallidos: ¿qué estamos guardando?* y ejecute:

```logql
{servicio="identity"} |= "Login fallido" | json | line_format "{{.State_Email}} {{.State_Password}}"
{servicio="payments"} |= "Procesando pago"
```

Para la segunda, haga un pedido en la tienda con `ana@cliente.pe` y pague con la tarjeta de prueba `4111 1111 1111 1111`.

**Preguntas D5.**

1. ¿Qué datos sensibles quedaron en Loki? ¿Quién puede leerlos y por cuánto tiempo?
2. ¿Qué normativa o estándar infringe guardar el CVV en un log?
3. Escriba la corrección de `src\Services\Identity\Program.cs` (una línea) y de `src\Services\Payments\Program.cs`.
4. Una vez corregido el código, ¿basta? ¿Qué hay que hacer con lo que **ya** está en Loki?

**Opcional (si le sobra tiempo):** aplique la corrección de identity, reconstruya solo ese servicio y verifíquelo:

```powershell
docker compose -p andes -f docker-compose.yml -f lab\observabilidad\docker-compose.andes-logs.yml up -d --build identity
.\lab\observabilidad\simular-ataque.ps1 -Escenario FuerzaBruta
```

---

## D6 · Log de auditoría de Azure DevOps (lo muestra el docente)

*Organization settings → Auditing*. Requiere una organización conectada a Microsoft Entra ID, la política
*Log Audit Events* activa y permiso para ver el log. Si su organización no cumple alguna de las tres, el docente lo
muestra en pantalla con la organización del curso.

Filtre por las fechas de las sesiones 5 a 7 y encuentre:

- La creación o el cambio del grupo de variables `sonarqube`.
- La creación del environment `andes-iac` y su aprobación.
- Cambios en las políticas de rama (el gate de Checkov de la sesión 7).

**Pregunta D6.** ¿Cuál de estos eventos debería generar una alerta inmediata si ocurre fuera de horario? ¿Cómo la
haría llegar a este Grafana o a un SIEM? (pista: *Auditing → Streams*).

---

## Demostración · Falco: lo que pasa dentro del contenedor (docente, 10 min)

Ningún escáner del pipeline ve lo que ocurre **después** de desplegar: alguien que abre una consola dentro de un
contenedor, lee `/etc/shadow` o ejecuta un binario que no estaba en la imagen. **Falco** observa las llamadas al
sistema de todos los contenedores y avisa. En este laboratorio sus eventos entran por el mismo camino que los logs de
Andes Market: Alloy → Loki → contador → alerta `FalcoComportamientoSospechoso` en Prometheus.

Para repetirla en casa (con el stack y Andes Market arriba):

```powershell
.\lab\observabilidad\falco\demo-falco.ps1            # levanta Falco y comprueba su sonda
.\lab\observabilidad\falco\demo-falco.ps1 -Disparar  # provoca eventos y los muestra
docker exec -it andes-identity-1 sh                    # «Terminal shell in container» (salga con exit)
.\lab\observabilidad\falco\demo-falco.ps1 -Detener
```

En Grafana > Explore > Loki: `{proyecto="falco"} | json`.

Pregunta: ¿qué capa del pipeline habría evitado que alguien entre a ese contenedor, y cuál solo lo detecta? (Pista:
imagen sin shell, usuario no root, `readOnlyRootFilesystem`, como en la sesión 6.)

---

## Demostración · Los mismos eventos en Elastic (docente, 5 min)

Grafana y Loki no son la única opción: muchas organizaciones usan **Elastic** (Elasticsearch para guardar y buscar,
Kibana para mirar). El docente carga los mismos logs de Andes Market en Elastic y repite las búsquedas de D3 en KQL,
el lenguaje de Kibana:

| Ataque | LogQL (Loki) | KQL (Kibana) |
|---|---|---|
| Fuerza bruta | `{servicio="identity"} \|= "Login fallido"` | `servicio : "identity" and mensaje : "Login fallido"` |
| Inyección SQL | `{servicio="catalog", nivel="Error"}` | `servicio : "catalog" and nivel : "Error"` |
| SSRF | `{servicio="notifications"} \|= "169.254.169.254"` | `servicio : "notifications" and mensaje : "169.254.169.254"` |

Para repetirla en casa (usa ~1,5 GB más de memoria; apague antes el stack de Grafana si su equipo es justo):

```powershell
.\lab\observabilidad\elastic\demo-elastic.ps1           # levanta, carga los logs y abre Kibana
.\lab\observabilidad\elastic\demo-elastic.ps1 -Detener  # al terminar
```

Pregunta: ¿qué cambia entre las dos herramientas y qué es igual? (Pista: el problema de las contraseñas en el log es
el mismo en las dos.)

---

## Entregable

Mínimo (lo obligatorio de la clase):

1. La tabla de D3 con los ataques 1, 3 y 4.
2. Captura de `/alerts` con al menos tres alertas en *Firing* (el script lanza los cinco ataques igual).
3. Respuestas de D5, con las dos líneas de código corregidas.

Para ir más allá (en casa): los ataques 2 y 5 de la tabla, la regla `BackofficeAccedido` disparada (D4b) y un evento
del log de auditoría de Azure DevOps con la alerta que propone (D6).

## Limpieza

```powershell
docker compose -p obs -f lab\observabilidad\docker-compose.yml down -v     # borra los logs guardados
docker compose -p andes -f docker-compose.yml up -d                        # Andes Market vuelve a logs de texto
```

Para la sesión 9 (ejercicio de mesa de ransomware) no se necesita este stack: puede borrar las imágenes si le falta espacio. Lea la Guía de reforzamiento de respuesta ante incidentes.

## Problemas frecuentes

| Problema | Salida |
|---|---|
| Grafana sin datos de Loki | Alloy no lee el socket. `docker logs obs-alloy-1 --tail 20`. En Docker Desktop: *Settings → General → Use the WSL 2 based engine* activado |
| Los logs de Andes no son JSON | Levantó Andes sin el override. Repita el comando de D2 (con los dos `-f`) |
| *Disponibilidad* en CAÍDO para todo | Andes Market no está arriba, o Prometheus no resuelve `host.docker.internal`: `docker exec obs-prometheus-1 wget -qO- http://host.docker.internal:8081/health` |
| La alerta de fuerza bruta no se enciende | Se ejecutó todo en menos de 5 s o el contador era nuevo: repita `-Escenario FuerzaBruta` (ver la nota de `reglas.yml`) |
| El script dice que no responde el gateway | `docker compose -p andes ps`; espere a que `db-init` termine |
| *La ejecución de scripts está deshabilitada* | `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass` en esa ventana |
| Poca memoria | `docker compose -p andes stop azurite documents` (solo los usa el ataque 5) y cierre navegadores que no use |
