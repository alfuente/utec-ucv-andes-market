# Prompts para Gemini · apoyo al modelado de amenazas

Estos prompts ayudan a **proponer** riesgos y controles. El modelo de amenazas lo hace la pareja: Gemini sugiere,
la pareja decide, y cada conclusión se verifica contra el diagrama, la descripción del sistema o el código.

## Reglas de uso

1. Use la cuenta de Gemini aprobada por la organización (Gemini en Google Workspace).
2. **Con Andes Market** puede pegar todo: es sintético.
3. **Con el módulo real del equipo:** sin nombres de servidores, IPs, URLs internas, secretos, datos personales ni
   código completo. Describa los componentes de forma genérica ("API de pagos .NET en AKS").
4. Pida siempre la salida en tabla, para pegarla en la planilla.
5. Gemini puede inventar servicios, nombres de configuración o CVE. Antes de copiar un control, confirme que existe.
6. Trabaje **un flujo o un componente por vez**: las respuestas sobre todo el sistema de una sola vez salen genéricas.

> Las columnas de las tablas son provisorias. Cuando esté definida la planilla del curso, reemplace la línea
> `COLUMNAS:` de cada prompt por las columnas de la planilla.

---

## P0 · Contexto (pegar una vez al inicio de la conversación)

```
Actúa como arquitecto de seguridad con experiencia en .NET, Azure y Kubernetes (AKS). Vamos a hacer el modelado
de amenazas de un sistema con STRIDE y, para datos personales, LINDDUN. No respondas hasta que te pida algo
concreto; por ahora solo confirma que entendiste el sistema con un resumen de 5 líneas.

Reglas para todas tus respuestas:
- Básate solo en la información que te doy. Si algo no está, dilo como supuesto o pregunta; no lo inventes.
- Cuando propongas un control, indica si es de aplicación (.NET), de Azure, de Kubernetes o del pipeline.
- Nombra servicios y opciones reales de Azure y Kubernetes; si no estás seguro de un nombre, dilo.
- Responde en español.

SISTEMA:
[pegar aquí las secciones 1 a 7 de descripcion-sistema.md]
```

## P1 · Activos, puntos de entrada y límites de confianza

```
Con el sistema descrito:
1. Lista los activos que un atacante querría comprometer, con su clasificación y en qué componente están.
2. Lista los puntos de entrada (desde internet, desde terceros, desde dentro del clúster y desde CI/CD).
3. Propón los límites de confianza que debería dibujar en el diagrama: entre qué zonas está cada uno y qué
   flujos (F1 a F23) lo cruzan.

Entrega tres tablas.
COLUMNAS tabla 1: Activo | Clasificación | Componente | Por qué es valioso
COLUMNAS tabla 2: Punto de entrada | Flujo | Quién puede llegar | Autenticación declarada
COLUMNAS tabla 3: Límite de confianza | Zona A | Zona B | Flujos que lo cruzan
```

## P2 · Amenazas STRIDE de un flujo, con riesgo inherente OWASP

Repita este prompt para cada flujo; priorice los que cruzan un límite de confianza.

```
Analiza el flujo [F13: orders-svc → payments-svc, HTTP 8080, viaja número de tarjeta, CVV y monto, sin
autenticación].

Para cada categoría STRIDE (Spoofing, Tampering, Repudiation, Information disclosure, Denial of service,
Elevation of privilege), propone las amenazas realistas de este flujo. Si una categoría no aplica, dilo en
una fila y explica por qué.

Para cada amenaza calcula el RIESGO INHERENTE con la OWASP Risk Rating Methodology, como si NO existiera
ningún control:
- Probabilidad (0-9) = promedio de: nivel de habilidad, motivación, oportunidad, tamaño del grupo de
  atacantes, facilidad de descubrimiento, facilidad de explotación, conocimiento público y detección de
  intrusiones.
- Impacto (0-9) = promedio de: pérdida de confidencialidad, integridad, disponibilidad y trazabilidad
  (técnico), y daño financiero, reputacional, incumplimiento y violación de privacidad (negocio). Usa el
  mayor de los dos si son muy distintos y dilo.
- Niveles: 0 a <3 BAJO, 3 a <6 MEDIO, 6 a 9 ALTO. Severidad con la matriz de OWASP (Nota, Baja, Media,
  Alta, Crítica).
Justifica en una frase los factores más altos.

COLUMNAS: ID | Flujo | Categoría STRIDE | Amenaza | Escenario de ataque | Probabilidad (0-9) | Nivel prob. | Impacto (0-9) | Nivel impacto | Severidad inherente | Justificación
```

## P3 · Amenazas de un componente y su plataforma

```
Analiza el componente [documents-svc] y la plataforma donde corre (pod en AKS, Storage Account con contenedor
"documentos", clave de la cuenta en un ConfigMap).

Separa las amenazas en tres grupos:
a) de la aplicación (.NET: código, validación, autorización, manejo de archivos),
b) de Kubernetes (pod, service account, red del clúster, ConfigMap y Secrets),
c) de Azure (Storage Account, red, identidad, registros).

COLUMNAS: ID | Grupo | Categoría STRIDE | Amenaza | Escenario | Probabilidad (0-9) | Impacto (0-9) | Severidad inherente (OWASP)
```

## P4 · Privacidad (LINDDUN)

```
Identifica amenazas de privacidad con LINDDUN (Linking, Identifying, Non-repudiation, Detecting, Data
disclosure, Unawareness, Non-compliance) sobre los datos personales y de tarjeta del sistema. Considera la Ley
29733 de Protección de Datos Personales del Perú y PCI DSS para los datos de tarjeta. No des asesoría legal;
señala qué habría que revisar con el área legal.

COLUMNAS: ID | Categoría LINDDUN | Dato afectado | Amenaza | Dónde ocurre (componente/flujo) | Impacto (0-9)
```

## P5 · Controles existentes, efectividad y riesgo residual (sesión 3)

```
Para esta amenaza [pegar la fila con su riesgo inherente] y estos controles que el equipo dice tener
[listar controles declarados], ayúdame a evaluar el riesgo residual.

1. Explica en detalle cómo funciona cada control y qué parte de la amenaza mitiga.
2. Dime qué evidencia concreta demostraría que el control existe y cubre todos los flujos (archivo de
   configuración, fragmento de código, política de Azure, prueba automatizada, alerta).
3. Indica qué factores de la OWASP Risk Rating Methodology reduce el control (por ejemplo facilidad de
   explotación, oportunidad, detección de intrusiones, o el impacto) y en cuánto, SOLO si el control es
   efectivo.
4. Con la efectividad que te indico [No existe / Declarado / Parcial / Efectivo / Efectivo y monitoreado],
   recalcula probabilidad, impacto y severidad residual. Un control Declarado o inexistente no reduce nada.
5. Si el residual sigue en Alta o Crítica, propone 1 control preventivo y 1 detectivo faltantes, indicando
   si son de aplicación (.NET), Azure, Kubernetes o pipeline, y marca con (licencia) lo que requiera un
   producto de pago.

COLUMNAS: ID amenaza | Control | Qué mitiga | Evidencia esperada | Efectividad | Factores que reduce | Prob. residual | Impacto residual | Severidad residual | Control faltante propuesto
```

## P6 · Mapear a OWASP Top 10:2025

```
Clasifica estas amenazas [pegar filas] según el OWASP Top 10:2025:
A01 Broken Access Control, A02 Security Misconfiguration, A03 Software Supply Chain Failures,
A04 Cryptographic Failures, A05 Injection, A06 Insecure Design, A07 Authentication Failures,
A08 Software or Data Integrity Failures, A09 Security Logging and Alerting Failures,
A10 Mishandling of Exceptional Conditions.
Agrega el CWE más cercano y, si aplica, el requisito de OWASP ASVS relacionado. Si una amenaza no calza en
ninguna categoría, dilo.

COLUMNAS: ID amenaza | Categoría OWASP 2025 | CWE | Requisito ASVS
```

## P7 · Confirmar una amenaza en el código

Útil para pasar del diagrama a la evidencia. Pegue solo el fragmento relevante.

```
Sospecho esta amenaza en el sistema: [describir, por ejemplo "un cliente puede ver pedidos de otros clientes
cambiando el número en la URL" (flujo F9)].

Este es el código del endpoint:
[pegar fragmento]

1. ¿El código confirma, descarta o no permite concluir la amenaza? Justifica señalando las líneas.
2. Si la confirma, describe la corrección mínima en .NET 8 y una prueba automatizada que la demuestre.
3. ¿Qué otra amenaza ves en este fragmento que no te pregunté?
```

## P8 · Abogado del diablo

```
Este es mi modelo de amenazas actual: [pegar la tabla de amenazas].
Actúa como un atacante con experiencia en Azure y Kubernetes, y como un auditor:
1. ¿Qué flujo o componente no analicé o analicé de forma superficial?
2. Dame las 5 amenazas más importantes que faltan, priorizadas, con su escenario de ataque.
3. ¿Qué amenaza de mi tabla está sobrevalorada o mal clasificada?
Usa la misma tabla de P2.
```

## P9 · Riesgo residual y backlog

```
Para cada amenaza con riesgo residual Alta o Crítica y su control faltante [pegar filas], estima el riesgo
residual si el control se implementa, y redacta un work item para Azure Boards: título, descripción,
criterio de aceptación verificable y etiqueta (amenaza, sesión del curso en que se trabaja: 4 SAST/DAST,
5 secretos/SCA/IaC/pipeline, 6 Kubernetes, 7 observabilidad).

COLUMNAS: ID amenaza | Severidad residual actual | Control faltante | Severidad residual esperada | Título del work item | Criterio de aceptación | Etiqueta
```

---

### Cómo combinarlos en las sesiones 2 y 3

| Sesión | Paso | Prompt | Tiempo aproximado |
|---|---|---|---|
| 2 | Al empezar | P0 y P1 | 10 min |
| 2 | Por cada flujo que cruza un límite de confianza | P2 (riesgo inherente) | 3–5 min por flujo |
| 2 | Para componentes con datos sensibles | P3 y P4 | 10 min |
| 2 | Antes de cerrar el modelo | P8 | 5 min |
| 3 | Por cada amenaza priorizada | P5 (controles, efectividad y riesgo residual) | 5 min por amenaza |
| 3 | Cuando un control necesita evidencia en el código | P7 | A demanda |
| 3 | Al cerrar | P6 y P9 | 15 min |
