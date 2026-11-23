# Laboratorio de la sesión 10 · taller final: su pipeline seguro

**Viernes 11 de diciembre (por confirmar) · 17:05 a 19:00 (Lima)** · Tema 15 · segundo bloque de la clase larga
(empieza después de la sesión 9 y una pausa de 10 minutos)

La última sesión es de ustedes: cada participante muestra **en 4 minutos** el pipeline seguro de su proyecto (o de
Andes Market), qué encontró y qué va a hacer con eso. El trabajo de consolidación se hace **antes** de la clase.

| Hora | Bloque |
|---|---|
| 17:05 | Apertura y orden de presentación |
| 17:10 | Clínica: dudas de último momento (5 min) |
| 17:15 | Demos: 4 minutos + 1 de comentarios por participante |
| 18:35 | Síntesis del curso y hoja de ruta |
| 18:50 | Encuesta y cierre |

---

## 1 · Antes del viernes: consolidar (60 a 90 min)

El viernes no hay tiempo entre la sesión 9 y la demo: todo esto se hace antes.

Trabaje sobre **su** proyecto en Azure DevOps. Si no tiene uno propio, use Andes Market. Marque cada punto y guarde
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

### La página de la Wiki

Cree la página `Pipeline seguro` en la Wiki de su proyecto con esta tabla completa (copie las cuatro tablas de
arriba con sus ✓ y un enlace a la evidencia de cada punto). Es su entregable final.

---

## 2 · La demo (4 minutos)

| Tiempo | Qué mostrar |
|---|---|
| 0:00 – 0:20 | El proyecto en una frase: qué hace y qué datos maneja |
| 0:20 – 1:20 | Una ejecución del pipeline: las capas y cuáles avisan o bloquean |
| 1:20 – 2:20 | **Un hallazgo de punta a punta:** dónde apareció, qué riesgo tiene, cómo se corrigió o por qué se aceptó |
| 2:20 – 3:00 | El gobierno: política de rama o aprobación en acción (un PR bloqueado vale más que una diapositiva) |
| 3:00 – 3:40 | El plan: los tres hallazgos principales en Boards, con dueño y fecha |
| 3:40 – 4:00 | Lo siguiente que haría si tuviera un mes más |

Consejos:

- Tenga **todo abierto en pestañas** antes de que le toque: la ejecución, SonarQube, el PR, Boards.
- Muestre ejecuciones ya terminadas. No lance el pipeline en vivo.
- Si algo falla, pase a la siguiente pestaña: el tiempo corre igual para todos.
- Tenga capturas de respaldo en la página de la Wiki.

## 3 · Cómo se evalúa

| Criterio | 1 · Inicial | 2 · En progreso | 3 · Logrado | 4 · Destacado |
|---|---|---|---|---|
| Cobertura del pipeline | 1 a 3 capas | 4 o 5 capas | 6 o más capas | Todas las que aplican, con justificación de las que no |
| Gestión de hallazgos | Lista sin priorizar | Priorizados | Plan en Boards con dueño y fecha | Además, una corrección por PR verificada en el pipeline |
| Gobierno | Sin políticas | PR obligatorio | PR, build validation y aprobaciones | Además, gate activo con criterio explícito |
| Operación | Nada | Tablero o alerta | Alerta probada | Alerta probada y playbook o post-mortem |
| Comunicación | Supera el tiempo o no se entiende | Clara pero sin foco | Clara, en tiempo, con un hallazgo de punta a punta | Además, conecta los hallazgos con el riesgo del negocio |

## Entregable

El enlace a la página `Pipeline seguro` de su Wiki, compartido en el chat de la clase antes de que empiece la clase del viernes (15:00).
