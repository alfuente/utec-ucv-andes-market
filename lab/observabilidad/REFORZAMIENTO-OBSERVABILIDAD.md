# Guía de reforzamiento · Observabilidad para seguridad desde cero

(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026 · lectura previa a la sesión 8 (viernes 4/12)

Hasta ahora el pipeline buscó problemas **antes** de desplegar. La observabilidad mira la aplicación **mientras
corre**: qué está pasando, si alguien la está atacando y si el ataque funcionó. Esta guía es para llegar a la clase
entendiendo qué son las métricas, los logs y las alertas, y para **leer** las consultas que usaremos (no hace falta
escribirlas desde cero). Lectura: 35 minutos. Ejercicio en papel: 10 minutos.

Al terminar debería poder explicar qué diferencia hay entre una métrica y un log, leer una consulta LogQL de cuatro
partes y decir cuándo una alerta es buena.

---

## 1. Por qué un curso de DevSecOps habla de observabilidad

Ningún pipeline encuentra todo. Algo va a llegar a producción con una falla, o alguien va a usar una credencial
robada. En ese momento hay tres preguntas que solo se responden si la aplicación **deja rastro**:

1. **¿Nos están atacando?** (detección)
2. **¿Funcionó el ataque?** (alcance)
3. **¿Qué hicieron exactamente?** (investigación y evidencia)

Si no hay registros, la respuesta a las tres es «no sabemos». Por eso OWASP incluye en su Top 10 la falla de
*registro y monitoreo insuficientes*, y por eso esta sesión va justo antes de la de respuesta a incidentes: **lo que
no se ve, no se puede responder**.

> **Monitoreo** es mirar indicadores que ya sabíamos que importaban («¿está arriba el servicio?»).
> **Observabilidad** es poder responder preguntas que no habíamos previsto («¿qué hizo esta cuenta entre las 3:10 y
> las 3:20?») a partir de los datos que la aplicación deja.

---

## 2. Las tres señales

| Señal | Qué es | Ejemplo en Andes Market | Pregunta que responde |
|---|---|---|---|
| **Métrica** | Un **número** que se mide cada cierto tiempo | Logins fallidos por minuto: 0, 0, 2, 37, 41 | ¿Cuánto? ¿Está subiendo? |
| **Log** | Un **evento** con texto y datos, en el momento en que ocurre | `Login fallido. Email=ana@andes.pe` a las 15:32:07 | ¿Qué pasó, a quién, cuándo? |
| **Traza** | El **recorrido** de una petición por varios servicios | gateway → orders → payments, 340 ms | ¿Por dónde pasó y dónde se demoró? |

Las métricas son baratas y rápidas para **avisar**. Los logs son detallados y sirven para **investigar**. En la
clase trabajamos con las dos primeras.

Una imagen para recordarlo: la **métrica** es el velocímetro del auto (un número que cambia); el **log** es la
bitácora del viaje (qué pasó y cuándo); la **traza** es el GPS con el recorrido completo.

---

## 3. Qué mirar cuando se piensa en seguridad

| Señal | Puede indicar |
|---|---|
| Muchos logins fallidos en poco tiempo, sobre todo a la misma cuenta | Fuerza bruta o relleno de credenciales |
| **Un login correcto justo después** de muchos fallidos | **El ataque funcionó** |
| Muchas respuestas 401 y 403 en rutas de administración | Alguien prueba accesos que no tiene |
| **Un 200** en una ruta de administración, para un usuario que no es administrador | **Acceso indebido logrado** |
| Errores de sintaxis SQL en el log | Intento de inyección SQL |
| Peticiones con `../` o rutas raras | Recorrido de directorios |
| Peticiones de un servicio interno hacia direcciones internas inesperadas | SSRF |
| Un servicio que deja de responder | Caída, o un ataque de denegación de servicio |

Fíjese en el patrón: **muchos intentos fallidos son ruido; el primer éxito después de ellos es el incidente**.

---

## 4. Las herramientas del laboratorio

```
 Aplicación ──logs──► Alloy ──► Loki ──────────┐
 (contenedores)        │                        ├──► Grafana (paneles, búsqueda, alertas)
                       └─cuenta señales─► Prometheus (métricas y reglas de alerta)
```

| Herramienta | Qué hace | Imagen |
|---|---|---|
| **Alloy** | Recoge los logs de los contenedores, los etiqueta y cuenta señales (por ejemplo, cada «Login fallido») | El cartero |
| **Loki** | Guarda los logs y permite buscarlos con **LogQL** | El archivo de cartas, ordenado por etiquetas |
| **Prometheus** | Guarda métricas cada pocos segundos, las consulta con **PromQL** y evalúa **reglas de alerta** | El medidor que anota números |
| **Grafana** | Muestra paneles, permite explorar logs y métricas, y manejar alertas | La pantalla |

Las cuatro son de código abierto y muy usadas. En Azure, el equivalente administrado es **Azure Monitor** (con Log
Analytics y KQL) y **Microsoft Sentinel** para seguridad; las ideas son las mismas.

---

## 5. Cómo se lee un log estructurado

Un log «de texto libre» es difícil de buscar. Un log **estructurado** (JSON) separa los datos en campos:

```json
{
  "Timestamp": "2026-12-04T15:32:07Z",
  "LogLevel": "Warning",
  "Category": "Identity",
  "Message": "Login fallido. Email=ana@andes.pe Password=********"
}
```

Además del contenido, Loki guarda **etiquetas** que pone Alloy, como `proyecto="andes"` y `servicio="identity"`.
Las etiquetas sirven para **elegir** qué logs mirar; el contenido sirve para **filtrar** dentro de ellos.

¿Ve algo raro en ese log? Andes Market escribe la **contraseña** en el log (aquí aparece tapada, pero en la
aplicación no). Lo veremos en clase: un log también puede ser una filtración.

---

## 6. LogQL en cuatro piezas

LogQL es el lenguaje de búsqueda de Loki. Casi todas las consultas del laboratorio tienen estas piezas:

| Pieza | Ejemplo | Qué hace |
|---|---|---|
| 1 · **Selector** (obligatorio) | `{servicio="identity"}` | Elige los logs por etiquetas |
| 2 · **Filtro de texto** | `\|= "Login fallido"` | Deja solo las líneas que contienen ese texto (`!=` las excluye) |
| 3 · **Parser** | `\| json` | Separa el JSON en campos para usarlos |
| 4 · **Conteo en el tiempo** | `count_over_time(… [1m])` | Convierte líneas en un número por minuto |

Leamos tres consultas del laboratorio, de izquierda a derecha:

```logql
{servicio="identity"} |= "Login fallido"
```

«De los logs del servicio identity, las líneas que dicen *Login fallido*.»

```logql
{servicio="gateway"} |= "Request finished" |= "/admin/"
```

«De los logs del gateway, las peticiones terminadas que pasaron por `/admin/`.» Dos filtros seguidos significan
**las dos cosas a la vez**.

```logql
sum by (servicio) (count_over_time({proyecto="andes"} |= "Login fallido" [1m]))
```

«Cuente por minuto las líneas con *Login fallido* de todo Andes Market y súmelas por servicio.» Esta ya no devuelve
líneas sino **un número**: se puede graficar y se puede usar para una alerta.

---

## 7. PromQL lo justo

En Prometheus cada métrica tiene un **nombre** y **etiquetas**. Muchas son **contadores**: números que solo suben
(«logins fallidos desde que partió el sistema»). Lo interesante no es el total sino **cuánto subió en un rato**:

```promql
sum(increase(loki_process_custom_login_fallido_total[1m])) > 10
```

«¿Cuántos logins fallidos se sumaron en el último minuto? ¿Más de 10?»

| Pieza | Significa |
|---|---|
| `loki_process_custom_login_fallido_total` | El contador que Alloy lleva con cada «Login fallido» |
| `[1m]` | La ventana: el último minuto |
| `increase(…)` | Cuánto subió el contador en esa ventana |
| `sum(…)` | Suma todas las series (por ejemplo, de varios contenedores) |
| `> 10` | La condición: si se cumple, hay alerta |

**Una advertencia que verá en clase:** como la cuenta se hace sobre una ventana de tiempo, una alerta **demora** en
encenderse y también en apagarse. No es un error: es la forma en que se calcula.

---

## 8. Alertas: cuándo una alerta es buena

Una regla de alerta tiene: **una consulta**, **una condición**, a veces **un tiempo mínimo** (`for: 20s`, «que se
cumpla durante 20 segundos»), una **severidad** y un **texto que dice qué hacer**.

Estados: **Inactive** (no se cumple) → **Pending** (se cumple, esperando el tiempo mínimo) → **Firing** (alerta
activa) → vuelve a **Inactive** cuando deja de cumplirse.

| Una buena alerta… | Una mala alerta… |
|---|---|
| Indica algo que **requiere acción** | Avisa de algo que nadie va a mirar |
| Dice **qué revisar** (la consulta, el servicio) | Solo dice «error» |
| Se enciende pocas veces y casi siempre con razón | Se enciende tanto que se ignora (**fatiga de alertas**) |
| Está en **git**, revisada por PR | Se creó a mano en la interfaz y nadie sabe que existe |

La fatiga de alertas es un riesgo de seguridad real: el día del ataque, la alerta importante queda enterrada entre
cien que nadie lee.

---

## 9. Lo que un log no debe guardar

Los logs se copian, se respaldan y los leen muchas personas. Nunca deben tener:

- Contraseñas, tokens, claves de API ni cookies de sesión.
- Números de tarjeta completos ni datos personales sensibles sin necesidad.
- El cuerpo completo de peticiones con datos de clientes.

Y deben tener lo necesario para investigar: **quién** (usuario o cuenta), **qué** (acción, ruta), **cuándo** (hora
con zona horaria), **desde dónde** (IP, servicio) y **resultado** (éxito, error, código HTTP).

Además, en un incidente los logs son **evidencia**: hay que protegerlos para que nadie los borre ni los modifique, y
guardarlos el tiempo suficiente.

---

## 10. Ejercicio en papel (10 min)

Estas son líneas de log simplificadas del servicio `identity`, en orden:

```
15:32:01  Warning  Login fallido. Email=admin@andes.pe
15:32:02  Warning  Login fallido. Email=admin@andes.pe
   … (37 líneas iguales, una por segundo) …
15:32:40  Warning  Login fallido. Email=admin@andes.pe
15:32:41  Information  Login correcto de admin@andes.pe
15:32:55  Information  GET /admin/pedidos respondió 200
15:33:10  Information  GET /admin/clientes/exportar respondió 200
```

1. ¿Qué tipo de ataque es? ¿Desde qué línea es un **incidente** y no solo un intento?
2. Escriba (o describa) la consulta LogQL para ver solo los logins fallidos.
3. ¿Qué haría con la cuenta `admin@andes.pe` en los próximos 5 minutos?
4. ¿Qué dato le falta a estas líneas para saber desde dónde vino el ataque?
5. La alerta `FuerzaBrutaLogin` exige más de 10 fallidos en un minuto. ¿Se habría encendido? ¿Habría avisado del
   login correcto?

**Respuestas.** (1) Fuerza bruta; desde las 15:32:41, cuando el login es correcto, y se confirma con el acceso a
`/admin/` y la exportación de clientes. (2) `{servicio="identity"} |= "Login fallido"`. (3) Bloquearla o cambiar su
clave, cerrar sus sesiones y revisar qué hizo desde las 15:32:41 (eso ya es respuesta a incidentes). (4) La IP de
origen (y el agente de usuario). (5) Sí se habría encendido por los fallidos, pero **no** avisa del login correcto: hace
falta otra regla que mire «éxito después de muchos fallos».

---

## 11. Autoevaluación

1. ¿Qué diferencia hay entre una métrica y un log?
2. ¿Por qué se dice que «lo que no se ve, no se puede responder»?
3. ¿Qué hace Alloy y qué hace Loki?
4. En `{servicio="gateway"} |= "/admin/"`, ¿qué parte es el selector y cuál es el filtro?
5. ¿Para qué sirve `count_over_time`?
6. ¿Por qué un contador se consulta con `increase` y no por su valor total?
7. ¿Qué es la fatiga de alertas y por qué es un riesgo?
8. Nombre tres cosas que un log nunca debe guardar.
9. Entre 40 respuestas 403 y una respuesta 200 en `/admin/pedidos`, ¿cuál es el incidente?
10. ¿Qué problema tiene una alerta creada a mano en la interfaz de Grafana?

**Respuestas.** (1) La métrica es un número en el tiempo; el log es un evento con detalle. (2) Sin registros no se puede
detectar, medir el alcance ni investigar. (3) Alloy recoge y etiqueta los logs; Loki los guarda y permite buscarlos.
(4) Selector: `{servicio="gateway"}`; filtro: `|= "/admin/"`. (5) Para convertir líneas de log en un número por
ventana de tiempo. (6) Porque el total solo crece; lo que importa es cuánto subió en un rato. (7) Recibir tantas
alertas que se ignoran, y la importante se pierde. (8) Contraseñas, tokens o claves, números de tarjeta (y datos
personales sensibles innecesarios). (9) La respuesta 200: el acceso se logró. (10) No está en git: no se revisa, no se
versiona y se pierde si se recrea Grafana.

---

## Glosario

| Término | Significado |
|---|---|
| Observabilidad | Poder responder preguntas sobre un sistema a partir de los datos que deja |
| Métrica | Valor numérico medido en el tiempo |
| Log | Registro de un evento, con hora y detalle |
| Traza | Recorrido de una petición entre servicios |
| Etiqueta (label) | Par nombre=valor que clasifica una serie o un log (`servicio="identity"`) |
| LogQL | Lenguaje de consultas de Loki |
| PromQL | Lenguaje de consultas de Prometheus |
| Contador | Métrica que solo sube |
| Regla de alerta | Consulta + condición + severidad + qué hacer |
| Fatiga de alertas | Exceso de alertas que lleva a ignorarlas |
| MTTD | Tiempo medio en detectar un incidente |
