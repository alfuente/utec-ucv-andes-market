# Sesión 9 · Ejercicio de mesa (TTX exprés) · Ransomware en Comercial Andina S.A.C.

(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026 · viernes 11 de diciembre · 15:35 a 17:15 (Lima)

Viernes 17:35. Una distribuidora peruana de consumo masivo deja de facturar: sus archivos están cifrados y una nota
exige un rescate. Ustedes son el **comité de crisis**. Tienen poco tiempo, información incompleta y un escenario que
cambia mientras deciden.

Esta es la versión **exprés**: seis decisiones, de 3 a 4 minutos cada una, con sorpresas. Lo que se mide es la
**calidad de la decisión y la coordinación** del comité, no la respuesta técnica perfecta.

| Hora (Lima) | Qué pasa |
|---|---|
| 15:00 | Antes del ejercicio: demostraciones del docente (gate de Checkov, Falco, alertas y Elastic) |
| 15:35 | Reglas, escenario, grupos y roles |
| 15:43 | Cada grupo a su sala: abrir la **sala de crisis**, preparar la bitácora y leer las tarjetas de rol (3 min) |
| 15:48 | **El ejercicio**: seis injects y sorpresas, contra el reloj |
| 16:25 | Vuelta a la sala principal: tablero de puntajes |
| 16:30 | Discusión guiada: qué decidimos, qué costó y cómo entró el atacante, con una **demostración del ataque a la cadena de suministro** sobre evidencias reales (PR, pipeline y auditoría) |
| 17:00 | Reflexión individual en la bitácora (componente individual; si no la termina, hasta el domingo 13/12) |
| 17:15 | Pausa; el taller final empieza a las 17:25 |

**Antes de la clase:** lea la **Guía de reforzamiento de respuesta ante incidentes** y téngala a mano, sobre todo las
secciones 5 a 8.

---

## El escenario

**Comercial Andina S.A.C.** es una distribuidora mediana de productos de consumo masivo, con unos 350 empleados, sede
en Lima y cuatro sucursales regionales. Sus sistemas clave son el ERP, la facturación y una tienda en línea. Su base
de clientes tiene datos personales: nombres, DNI, correos e historial de compras.

El área de TI desarrolla y despliega sus propias aplicaciones con un pipeline en Azure DevOps y un agente de
compilación autohospedado en la red interna.

---

## Grupos y roles

Los grupos son **nuevos**: el docente los arma mezclando integrantes de **distintas parejas y módulos**. Nadie queda
con su pareja de siempre. Los roles los asigna el docente al empezar, y puede que le toque uno lejano a su trabajo
diario: es a propósito.

| Integrantes | Roles |
|---|---|
| 5 | Gerencia general (CEO) · Tecnología · Legal · Comunicaciones · Marketing |
| 4 | CEO · Tecnología · Legal · Comunicaciones y Marketing |
| 3 | Tecnología · Dirección y Legal · Comunicaciones y Marketing |

Además, en el primer minuto el grupo designa un **líder del incidente** y quién lleva la **bitácora**. Pueden ser
personas que también tienen otro rol.

### Tarjetas de rol

**Gerencia general (CEO).** Preside el comité y decide lo que es del negocio: qué se detiene, qué se prioriza, si se
paga o no, a quién se llama afuera. *Pregúntese:* ¿qué escuché de TI y de Legal antes de decidir? *Trampa:* decidir
solo y rápido para «mostrar liderazgo».

**Tecnología (TI / Seguridad).** Contiene, preserva evidencia, encuentra la entrada y recupera desde algo limpio.
*Pregúntese:* ¿esto detiene la propagación sin destruir la evidencia? ¿Cerré la puerta antes de reconectar? *Trampa:*
apagar todo o restaurar a la carrera.

**Legal / Cumplimiento.** Plazos y autoridades: protección de datos (48 horas), seguridad digital, denuncia,
contratos y evidencia. *Pregúntese:* ¿desde qué hora corre el plazo y quién lo está llevando? *Trampa:* esperar a
«saber todo» para notificar.

**Comunicaciones.** Una sola voz hacia prensa, clientes y personal, con el mensaje acordado con Gerencia y Legal.
*Pregúntese:* ¿esto es verdad, es verificable y compromete una próxima actualización? *Trampa:* negar, especular o
dar detalles técnicos.

**Marketing / Negocio.** Clientes, redes sociales y tienda en línea. *Pregúntese:* ¿qué necesita saber y hacer el
cliente ahora? *Trampa:* promociones para «cambiar el foco» o borrar comentarios.

---

## Las reglas

1. **El reloj manda.** Cada inject tiene 3 o 4 minutos. La decisión (A, B, C o D) se registra en la bitácora **antes**
   de que termine el tiempo. Una decisión fuera de tiempo **no suma puntos**.
2. **Anuncia el rol responsable.** Si el inject es de un rol (por ejemplo, Legal), todos pueden opinar, pero la
   decisión la anuncia ese rol. Si es de todos, la anuncia el líder del incidente.
3. **Una línea de por qué.** Cada decisión lleva una frase con el motivo. Sin motivo, se discute en el cierre.
4. **Habrá sorpresas.** Pueden llegar en medio de una deliberación y cambiar lo que sabían. Regístrenlas en la
   bitácora con la hora.
5. **No se mira la hoja de otros grupos.** Es un ejercicio, no un examen, pero el aprendizaje está en decidir.
6. **El facilitador no responde preguntas sobre el escenario** durante el reloj: decidan con lo que saben, como en
   la realidad.

### Cómo llegan los injects

Los injects llegan por la **sala de crisis**, una página web que el docente comparte en el chat, y las decisiones se
registran en la planilla compartida **Bitácora TTX**:

1. Al entrar a su sala, abra la sala de crisis, elija **su grupo** (Grupo 1, 2, 3…) y lea el escenario y las tarjetas
   de rol.
2. Cuando empieza un inject, el docente envía a todas las salas un mensaje con una **palabra clave**. Escríbanla en la
   página y aparece el inject: la hora simulada, el rol que decide, la pregunta, las opciones A a D y un **reloj**.
3. Las sorpresas llegan igual, con su propia palabra. Si llega una mientras corre un inject, el reloj de ese inject
   sigue corriendo.
4. Cada grupo registra en **su** hoja de la Bitácora (*Grupo 1*, *Grupo 2*…): integrantes y roles, una fila por
   decisión (letra, hora, rol que la anunció y por qué), una bitácora libre y, al final, la reflexión individual.

Basta con que una persona por grupo comparta la página en pantalla, pero todos pueden abrirla. Si la página no
carga, el docente pega el inject en el chat de la sala.

### Puntaje

Cada inject vale entre 15 y 20 puntos según la decisión (100 en total, más un bono por una sorpresa). Al final, el
puntaje se traduce en un **costo estimado del incidente** para la empresa: a mejores decisiones, menor costo. Los
puntajes se comparan en el cierre.

---

## La reflexión individual (17:00 a 17:15)

Cada integrante completa su fila en la sección **Reflexión individual** de la hoja de su grupo:

1. ¿Qué decisión tomé, defendí o cuestioné desde mi rol?
2. ¿Qué haría distinto en un incidente real?
3. ¿Qué control de DevSecOps visto en el curso habría evitado este incidente o lo habría acortado?

El rol que asumió y esta reflexión forman el **componente individual del ejercicio** del plan de evaluación (3 de los
10 puntos individuales).

---

## Si algo falla

| Situación | Qué hacer |
|---|---|
| No puede abrir la planilla | Pida a otro integrante que comparta su pantalla en la sala y siga desde ahí |
| Se cayó de la sala | Vuelva a la reunión; el docente lo reasigna a su sala |
| Falta alguien de un rol | Aplique los reemplazos: si falta Tecnología, lo asume el CEO con apoyo de todos; si falta el CEO, lo asume Legal; Comunicaciones y Marketing se cubren entre sí |
| No ve el inject en la hoja | Recargue la página de la planilla y avise en la sala |
