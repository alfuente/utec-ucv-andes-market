# Post-mortem · <nombre del incidente>

> Sin culpables: describimos qué hizo el sistema y por qué tenía sentido para cada persona hacer lo que hizo con la
> información que tenía. El objetivo es que no vuelva a pasar, no encontrar a quién castigar.

| Campo | Valor |
|---|---|
| Fecha del incidente | |
| Detectado | <fecha y hora> por <quién o qué> |
| Contenido | <fecha y hora> |
| Severidad | Crítica / Alta / Media / Baja |
| Líder del incidente | |
| Estado | Abierto / Contenido / Cerrado |

## 1. Resumen (3 a 5 líneas)

Qué pasó, a qué afectó y cómo se resolvió, en lenguaje que entienda la gerencia.

## 2. Impacto

- Sistemas afectados:
- Datos expuestos (tipo y volumen estimado):
- Clientes afectados:
- Tiempo de exposición:
- Obligaciones de notificación (ANPD en 48 horas, clientes, pasarela de pagos):

## 3. Línea de tiempo (hora de Lima, UTC−5)

| Hora | Evento | Fuente de la evidencia |
|---|---|---|
| | | |

Métricas: tiempo hasta detectar = ___ · tiempo hasta contener = ___

## 4. Causa raíz y factores contribuyentes

Use los «5 porqués» o separe en: cómo entró, por qué no se detectó antes, por qué el daño fue tan grande.

## 5. Qué funcionó

## 6. Qué no funcionó

## 7. Acciones de mejora

Cada acción es un work item en Azure Boards con etiqueta `postmortem`.

| # | Acción | Tipo (prevenir / detectar / responder) | Dueño | Fecha | Work item |
|---|---|---|---|---|---|
| 1 | | | | | |

## 8. Lecciones para el resto de la organización
