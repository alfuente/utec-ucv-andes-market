# Guía de reforzamiento · Respuesta ante incidentes desde cero

(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026 · lectura previa a la sesión 9 (viernes 11/12)

El viernes 11 hacemos un **ejercicio de mesa (TTX)**: un ransomware en una empresa peruana, en grupos nuevos, con
roles de un comité de crisis y decisiones contra el reloj. Esta guía le da el vocabulario y los criterios para
decidir bien. No hace falta experiencia previa. Lectura: 35 minutos.

Al terminar debería poder explicar las fases de la respuesta, por qué **aislar** es mejor que **apagar**, por qué no
se recomienda pagar un rescate, qué plazos legales corren en Perú y qué hace cada rol del comité.

---

## 1. Evento, incidente y crisis

| Término | Qué es | Ejemplo |
|---|---|---|
| **Evento** | Algo observable que pasó | 40 logins fallidos en un minuto |
| **Incidente** | Un evento que compromete o amenaza la confidencialidad, integridad o disponibilidad | El login 41 es correcto y la cuenta exporta clientes |
| **Crisis** | Un incidente que afecta al negocio completo y exige decisiones de la dirección | Ransomware: no se factura, hay datos filtrados y llama la prensa |

En una crisis, el problema deja de ser solo técnico: hay clientes, prensa, reguladores, dinero y reputación. Por eso
el comité tiene roles que no son de TI.

---

## 2. Las fases de la respuesta

La guía de referencia es **NIST SP 800-61 Rev. 3** (2025), que ordena la respuesta según las funciones del NIST
Cybersecurity Framework 2.0. Las fases clásicas siguen siendo la forma más simple de pensarla:

| Fase | Qué se hace | Pregunta clave |
|---|---|---|
| **Preparación** | Plan, roles, contactos, respaldos probados, registros, ejercicios como el del viernes | ¿Estamos listos antes de que pase? |
| **Detección y análisis** | Confirmar qué pasa, su alcance y su severidad | ¿Qué está pasando y qué tan grave es? |
| **Contención** | Cortar la propagación sin destruir evidencia | ¿Cómo evitamos que empeore? |
| **Erradicación** | Sacar al atacante y cerrar la puerta por la que entró | ¿Cómo entró y está cerrado? |
| **Recuperación** | Volver a operar desde algo **limpio** | ¿Cómo volvemos sin reinfectarnos? |
| **Lecciones aprendidas** | Post-mortem sin culpables y mejoras que se puedan verificar | ¿Qué cambiamos para que no se repita? |

Las fases se superponen: mientras TI contiene, Legal ya está corriendo un plazo y Comunicaciones ya tiene a la prensa
encima.

---

## 3. Los roles del comité de crisis

| Rol | Responsabilidad | Error típico |
|---|---|---|
| **Gerencia general (CEO)** | Preside el comité y toma las decisiones de negocio (pagar o no, qué se detiene) | Decidir solo, sin TI ni Legal |
| **Tecnología (TI / Seguridad)** | Contención, evidencia, erradicación y recuperación | Apagar todo o restaurar antes de cerrar la entrada |
| **Legal / Cumplimiento** | Obligaciones de notificación, autoridades, contratos y evidencia con valor legal | Esperar a «saber todo» y dejar vencer los plazos |
| **Comunicaciones** | Una sola voz hacia prensa, clientes y personal | Negar, especular o dar detalles técnicos |
| **Marketing / Negocio** | Clientes, canales digitales y comercio electrónico | Promociones para «cambiar el foco» o borrar comentarios |

Además, siempre hay un **líder del incidente** (coordina, decide prioridades y lleva el reloj; no investiga) y alguien
que lleva la **bitácora**: qué se decidió, quién, a qué hora y por qué. Sin bitácora no hay post-mortem ni defensa
ante el regulador.

---

## 4. Severidad: no todo es «crítico»

Una forma simple de clasificar es cruzar **impacto** (a quién y cuánto afecta) con **urgencia** (qué tan rápido
empeora):

| | Urgencia baja | Urgencia alta |
|---|---|---|
| **Impacto alto** (datos personales, operación detenida) | Alta | **Crítica** |
| **Impacto bajo** (un equipo, sin datos sensibles) | Baja | Media |

La severidad decide **a quién se despierta**, cuánto se gasta y qué se comunica. Un ransomware con datos de clientes
extraídos es crítico desde el minuto uno.

---

## 5. Contener sin destruir

| Hacer | No hacer | Por qué |
|---|---|---|
| **Aislar** segmentos de red y equipos afectados | Apagar todo de golpe | Apagar destruye la memoria (claves, procesos del atacante) y puede corromper datos |
| **Desconectar** los respaldos de la red | Usar los respaldos en red para restaurar ya | Si están conectados, el ransomware también los cifra |
| **Preservar** registros y evidencia | «Limpiar» los equipos antes de analizar | Sin evidencia no se sabe cómo entró ni se puede denunciar |
| Rotar credenciales **después** de sacar la persistencia | Rotar primero y dejar al atacante dentro | Si sigue dentro, verá las claves nuevas |
| Cerrar el vector de entrada **antes** de reconectar | Restaurar y reconectar el mismo día sin más | Se reinfecta desde la misma puerta |

---

## 6. Ransomware: lo que hay que saber

- **Doble extorsión.** Hoy casi todos los grupos primero **roban** los datos y después **cifran**. Aunque usted
  recupere sus sistemas desde respaldos, amenazan con publicar lo robado.
- **Pagar no se recomienda.** No garantiza recibir el descifrador ni que borren los datos, financia el delito, marca a
  la empresa como «pagadora» y puede tener consecuencias legales. La decisión es de la dirección, con asesoría y
  autoridades, nunca de una persona sola.
- **Respaldos 3-2-1.** Tres copias, en dos medios distintos, una **fuera de línea** o inmutable. Y **probadas**: un
  respaldo que nunca se restauró es una esperanza, no un respaldo.
- **Recuperación limpia.** Restaurar en un entorno aislado, validar que el respaldo es anterior a la entrada del
  atacante y que no trae su persistencia, y recién entonces volver a producción.

---

## 7. Comunicación: una sola voz

1. **Un vocero.** Todo lo externo pasa por Comunicaciones, con el mensaje acordado con Gerencia y Legal.
2. **No negar y no especular.** «Estamos investigando un incidente de seguridad, activamos nuestro protocolo y
   daremos una actualización a las 12:00» es mejor que «no pasó nada» o que «fue un grupo ruso con un exploit…».
3. **Comprometer la próxima actualización** con hora, y cumplirla.
4. **Comunicación interna primero**: el personal no debe enterarse por la prensa.
5. **Clientes**: lenguaje simple, qué pasó, qué datos, qué hacemos y qué pueden hacer ellos, con un canal de atención.

---

## 8. Plazos y autoridades en Perú

| Obligación | Plazo | Norma |
|---|---|---|
| Notificar a la **Autoridad Nacional de Protección de Datos Personales** un incidente que afecte datos personales | **48 horas** desde que se toma conocimiento, aunque se haya resuelto internamente | Reglamento de la Ley 29733, D.S. N.° 016-2024-JUS (vigente desde marzo de 2025) |
| Informar a los **titulares** (los clientes) cuando corresponda | En el mismo plazo, en lenguaje sencillo | Mismo reglamento |
| Reportar al **Centro Nacional de Seguridad Digital** si el incidente ocurre en el entorno digital | Según la normativa de seguridad digital | Marco de seguridad digital |
| **Denuncia** del delito informático | Lo antes posible | DIVINDAT de la Policía Nacional |

> Esto es material de un curso, no asesoría legal. En un caso real, el plazo y lo que se notifica lo define el área
> legal con la normativa vigente.

El reloj de 48 horas empieza a correr **cuando la empresa se entera**, no cuando termina la investigación. Por eso
Legal entra al comité desde el principio.

---

## 9. Del incidente al DevSecOps

Casi todos los incidentes se pueden contar como una **cadena**: cómo entraron, cómo se movieron, qué tomaron. Cada
sesión del curso corta un eslabón:

| Eslabón | Control del curso | Sesión |
|---|---|---|
| Un token o clave publicada en un repositorio | Escaneo de secretos (Gitleaks) bloqueante y tokens con alcance mínimo y vencimiento | 4 y 5 |
| Una dependencia o imagen comprometida | SCA, SBOM, escaneo de imágenes | 4 y 5 |
| Un agente de compilación con acceso a todo | Agentes aislados y con permisos mínimos; aprobaciones en el pipeline | 4 y 7 |
| Movimiento lateral dentro de la red o del clúster | Segmentación, NetworkPolicy, RBAC mínimo | 6 |
| Infraestructura expuesta (puertos, almacenamiento público) | Revisión de IaC con Checkov y políticas propias | 7 |
| Nadie se dio cuenta durante días | Registros, alertas y paneles | 8 |
| No hay cómo volver | Respaldos probados y recuperación limpia | 9 |

---

## 10. Post-mortem sin culpables

Después del incidente se escribe un post-mortem: línea de tiempo, causa raíz, qué funcionó, qué no y **acciones de
mejora con responsable y fecha**. «Sin culpables» no significa sin responsabilidad: significa buscar **qué permitió
el error** (un token sin vencimiento, una alerta silenciada, un respaldo nunca probado) en vez de a quién castigar.
Si la conclusión es «la persona X se equivocó», la próxima persona cometerá el mismo error.

---

## 11. Cómo prepararse para el ejercicio del viernes

- **Grupos nuevos.** No trabajará con su pareja de siempre: los grupos mezclan integrantes de distintas parejas y
  módulos. Así funciona un comité de crisis real: gente que no siempre trabaja junta.
- **Roles asignados.** El docente asigna los roles al empezar. Puede que le toque uno lejano a su trabajo (Legal o
  Comunicaciones, por ejemplo): es a propósito.
- **Contra el reloj.** Cada situación (*inject*) se decide en 3 a 4 minutos. Si no registran la decisión a tiempo,
  esa decisión no suma puntos.
- **Habrá sorpresas.** El escenario cambia mientras deciden.
- **Se evalúa la calidad de la decisión y la coordinación**, no la respuesta técnica perfecta. El rol que asuma y lo
  que registre en la bitácora cuentan para el componente individual.
- **Lleve a mano** esta guía, en especial las secciones 5, 6, 7 y 8.

---

## 12. Autoevaluación

1. ¿Qué diferencia hay entre un evento y un incidente?
2. ¿Por qué aislar es mejor que apagar?
3. ¿Por qué hay que desconectar los respaldos de la red durante un ransomware?
4. Nombre dos razones para no pagar un rescate.
5. ¿Qué es la doble extorsión?
6. ¿Cuál es el plazo para notificar a la Autoridad de Protección de Datos Personales en Perú y desde cuándo corre?
7. ¿Qué hace el líder del incidente y qué no hace?
8. ¿Por qué se rotan las credenciales después de sacar la persistencia del atacante?
9. Un periodista pregunta si hubo un ataque. ¿Qué tres cosas debe tener la respuesta?
10. ¿Qué significa «post-mortem sin culpables»?

**Respuestas.** (1) El evento es algo observable; el incidente compromete o amenaza la confidencialidad, integridad o
disponibilidad. (2) Porque contiene la propagación sin destruir la evidencia en memoria ni corromper datos. (3) Porque
si están conectados también se cifran. (4) No garantiza la recuperación ni el borrado de los datos, financia el delito,
marca a la empresa y puede tener consecuencias legales. (5) Robar los datos antes de cifrarlos y amenazar con
publicarlos. (6) 48 horas desde que se toma conocimiento del incidente. (7) Coordina, prioriza y lleva el reloj; no
investiga ni ejecuta. (8) Porque si el atacante sigue dentro, ve las credenciales nuevas. (9) Confirmar que se investiga
un incidente, no especular y comprometer una próxima actualización con hora. (10) Buscar las condiciones que
permitieron el error para cambiarlas, en vez de buscar a quién castigar.

---

## Glosario

| Término | Significado |
|---|---|
| TTX | *Tabletop exercise*: ejercicio de mesa que simula un incidente para practicar decisiones |
| Inject | Una novedad que el facilitador introduce en el escenario |
| Comité de crisis | Grupo de la dirección y áreas clave que decide durante el incidente |
| Líder del incidente | Quien coordina la respuesta y lleva el reloj |
| Bitácora | Registro de decisiones con hora, autor y motivo |
| Contención | Acciones para que el incidente no se propague |
| Erradicación | Sacar al atacante y cerrar la entrada |
| Persistencia | Lo que deja el atacante para volver a entrar |
| IOC | Indicador de compromiso: una IP, un archivo o un dominio asociado al ataque |
| Doble extorsión | Robar y cifrar, y amenazar con publicar |
| Respaldo 3-2-1 | Tres copias, dos medios, una fuera de línea |
| Post-mortem | Análisis posterior al incidente, con acciones de mejora |
