# Laboratorio de la sesión 10 · taller final: su pipeline seguro

**Viernes 11 de diciembre · 17:20 a 19:00 (Lima)** · Tema 15 · segundo bloque de la clase larga
(empieza después del ejercicio de ransomware, la pausa y las demostraciones del docente)

La última sesión es de ustedes: cada **pareja** muestra **en 4 minutos** el pipeline seguro de su módulo (o de
Andes Market), qué encontró y qué va a hacer con eso. Es la presentación del entregable **E5** del plan de
evaluación. El trabajo de consolidación se hace **antes** de la clase.

| Hora | Bloque |
|---|---|
| 17:20 | Apertura y orden de presentación |
| 17:25 | Presentaciones: 4 minutos por equipo + 2 de preguntas (una a cada integrante) |
| 18:07 | Holgura para presentaciones que se reintentan |
| 18:12 | Coevaluación en el formulario (5 min) |
| 18:17 | Síntesis del curso y hoja de ruta |
| 18:32 | Retroalimentación general, encuesta y cierre |

**Fechas del plan de evaluación que tocan esta sesión** (23:59, hora de Perú; ninguna vence un día de clase):

| Qué | Fecha |
|---|---|
| E4 · Pipeline seguro del módulo (puntos A, B y D de la lista) | domingo 6/12 |
| E5 · Ficha de cierre en la Wiki y página `Pipeline seguro` completa | miércoles 9/12 |
| Presentación de E5 | viernes 11/12, en clase |
| Coevaluación (si no la completó en clase) | domingo 13/12 |

---

## 1 · Antes del viernes: consolidar

El viernes no hay tiempo entre la sesión 9 y la presentación: todo esto se hace antes, y queda entregado en E4
(domingo 6/12) y E5 (miércoles 9/12).

Trabaje sobre el proyecto **de la pareja** en Azure DevOps. Si no tiene uno propio, use Andes Market. Marque cada punto y guarde
la evidencia: la va a necesitar en la demo.

### A · El pipeline

| # | Capa | Sesión | Evidencia | ✓ |
|---|---|---|---|---|
| 1 | Secretos (Gitleaks) | 4 | Stage en verde o hallazgos gestionados | |
| 2 | SAST (Semgrep y SonarQube) | 4 y 5 | Issues en SonarQube | |
| 3 | Dependencias y SBOM (Trivy) | 4 | SBOM en los artefactos de la ejecución | |
| 4 | Contenedores (Hadolint, Trivy image) | 5 | Antes y después del Dockerfile endurecido | |
| 5 | Kubernetes (Kubescape, Trivy config) | 5 | Hallazgos de manifiestos | |
| 6 | DAST (ZAP) | 4 | Solo si tiene un ambiente de prueba; si no, explique por qué no | |
| 7 | IaC (Checkov con política propia) | 7 | Política de la organización en el repositorio | |
| 8 | SonarQube con quality gate | 5 | Proyecto con *Andes-Seguridad* (o el suyo) asociado | |

### B · El gobierno del repositorio

| # | Control | Sesión | ✓ |
|---|---|---|---|
| 9 | `main` con PR obligatorio, revisor mínimo y build validation del pipeline de seguridad | 2 y 7 | |
| 10 | Environment de despliegue con *Approvals* | 6 y 9 | |
| 11 | Secretos solo en grupos de variables secretos (ninguno en el código ni en el YAML) | 4 | |
| 12 | PAT: solo los necesarios, con alcance mínimo y vencimiento corto | 9 | |

### C · Operación

| # | Control | Sesión | ✓ |
|---|---|---|---|
| 13 | Un tablero o consulta de seguridad y al menos una alerta probada | 8 | |
| 14 | Post-mortem o playbook en la Wiki | 9 | |

### D · Gestión de hallazgos

| # | Qué | ✓ |
|---|---|---|
| 15 | Los **tres** hallazgos más importantes, cada uno como work item en Boards con dueño y fecha | |
| 16 | Al menos una corrección hecha por PR que hizo bajar un hallazgo | |
| 17 | Las excepciones justificadas: motivo, responsable y fecha de revisión, en el código y en SonarQube | |
| 18 | Decisión sobre el gate: ¿bloquea hoy? Si no, ¿cuándo y con qué criterio? | |

No hace falta tener los 18 puntos. Hace falta saber **cuáles faltan y por qué**.

**Núcleo mínimo** (si el tiempo no le alcanza, asegure estos seis y explique el resto en la Wiki):

| # | Qué | Por qué es el mínimo |
|---|---|---|
| 1 | Secretos (Gitleaks) | Es la entrada del atacante en el TTX |
| 2 | SAST (Semgrep y SonarQube) | La capa que todos ya tienen andando |
| 3 | Dependencias y SBOM (Trivy) | Cadena de suministro |
| 9 | `main` con PR obligatorio y build validation | Sin esto, el pipeline es opcional |
| 15 | Tres hallazgos en Boards con dueño y fecha | Es el plan que presenta |
| 18 | Decisión sobre el gate | Es la pregunta que le van a hacer |

Lo demás (contenedores, Kubernetes, DAST, IaC, operación) suma, pero no es obligatorio para presentar.

### La página de la Wiki

Cree la página `Pipeline seguro` en la Wiki de su proyecto con esta tabla completa (copie las cuatro tablas de
arriba con sus ✓ y un enlace a la evidencia de cada punto). Forma parte de la evidencia de E5 y se entrega el
miércoles 9/12.

---

## 2 · La presentación (4 minutos por pareja)

| Tiempo | Qué mostrar |
|---|---|
| 0:00 – 0:20 | El proyecto en una frase: qué hace y qué datos maneja |
| 0:20 – 1:20 | Una ejecución del pipeline: las capas y cuáles avisan o bloquean |
| 1:20 – 2:20 | **Un hallazgo de punta a punta:** dónde apareció, qué riesgo tiene, cómo se corrigió o por qué se aceptó |
| 2:20 – 3:00 | El gobierno: política de rama o aprobación en acción (un PR bloqueado vale más que una diapositiva) |
| 3:00 – 3:40 | El plan: los tres hallazgos principales en Boards, con dueño y fecha |
| 3:40 – 4:00 | Lo siguiente que harían si tuvieran un mes más (el roadmap actualizado) |

Después, el docente hace **una pregunta a cada integrante** (2 minutos en total). La respuesta cuenta para el
componente individual (2 puntos).

Consejos:

- Repártanse la presentación: los dos integrantes hablan.
- Tengan **todo abierto en pestañas** antes de que les toque: la ejecución, SonarQube, el PR, Boards.
- Muestre ejecuciones ya terminadas. No lance el pipeline en vivo.
- Si algo falla, pasen a la siguiente pestaña: el tiempo corre igual para todos.
- Tengan capturas de respaldo en la página de la Wiki.

## 3 · Cómo se evalúa

La presentación y la evidencia se califican con la rúbrica de **E5** (15 % de la nota) del plan de evaluación:

| Criterio | Peso | Qué se mira |
|---|---|---|
| Señales de seguridad | 35 % | 3 señales ligadas a amenazas del modelo, con evento, fuente, umbral, responsable y acción; una implementada y probada |
| Riesgo y evolución | 35 % | Residual final frente al inherente, evolución de hallazgos en SonarQube y madurez actual frente a la inicial |
| Presentación y roadmap | 30 % | 4 minutos, clara; roadmap actualizado; cada integrante responde bien su pregunta |

Los puntos A, B y D de la lista son la evidencia de **E4** (25 %), que se entrega antes, el domingo 6/12. Las
escalas completas, de 1 a 4, están en el plan de evaluación.

## Coevaluación

Al cerrar la sesión, cada integrante reparte 100 puntos entre los miembros de su pareja según el aporte real. Solo lo
ve el docente. Si no alcanza a completarlo en clase, el plazo es el domingo 13/12.
