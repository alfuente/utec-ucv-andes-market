> **Autoestudio.** La sesión 9 del viernes 11/12 usa el **TTX exprés** de ransomware (`lab/ttx/GUIA-TTX.md`). Este
> ejercicio de cadena de suministro queda como práctica opcional para quien quiera profundizar.

# Laboratorio de la sesión 9 · respuesta ante incidentes

**Práctica opcional · Tema 14 · después de la clase del viernes 11 de diciembre.** El docente muestra parte de estas
evidencias en el debrief del TTX; aquí puede recorrer el incidente completo a su ritmo.

Lunes 7 de diciembre, 08:55. La guardia de turno encuentra una alerta del domingo de madrugada: el servicio
`notifications` de **producción** está llamando a la IP de metadatos de Azure y a un dominio desconocido. Ustedes son
el equipo de respuesta. Tienen las evidencias, acceso a Azure DevOps y una hora.

El ejercicio es por equipos de 3 a 5 personas. La investigación es sobre evidencias simuladas; la contención incluye
**acciones reales** en su propia organización de Azure DevOps.

| Paso | Qué hace | Tiempo |
|---|---|---|
| 0 | Tarea previa: un PAT para revocar | antes |
| R0 | Equipos y roles | 5 min |
| R1 | Detección y análisis: línea de tiempo y alcance | 20 min |
| R2 | Contención: acciones reales en Azure DevOps | 15 min |
| R3 | Erradicación y recuperación | 10 min |
| R4 | Post-mortem en la Wiki y acciones en Boards | 20 min |
| — | Presentación de cada equipo | 15 min |

Fases según **NIST SP 800-61 Rev. 3** (2025), que ordena la respuesta con las funciones del NIST CSF 2.0:
*Detect* (R1), *Respond* (R2), *Recover* (R3) y la mejora continua (R4).

---

## 0 · Tarea previa (antes del viernes, 5 min)

1. `git pull` en su copia del repositorio.
2. En Azure DevOps: *User settings → Personal access tokens → New Token*.
   Nombre `incidente-simulado`, alcance **Code (Read)**, vencimiento 7 días. Copie el valor en un lugar temporal:
   lo revocará en clase.
3. Confirme que es administrador de su proyecto y que su pipeline `seguridad` existe (sesiones 4 a 7).
4. Opcional: el stack de observabilidad de la sesión 8 levantado, para comparar con la alerta del escenario.

---

## R0 · Equipos y roles (5 min)

| Rol | Responsabilidad |
|---|---|
| **Líder del incidente** | Decide, prioriza y lleva el reloj. No investiga: coordina |
| **Analista** | Lee las evidencias y arma la línea de tiempo |
| **Plataforma** | Ejecuta las acciones en Azure DevOps y documenta cada una con hora |
| **Comunicaciones y legal** | Responde a los mensajes externos y evalúa las obligaciones de notificación |
| **Escriba** | Bitácora de decisiones: qué se decidió, quién, a qué hora y por qué |

Con 3 personas: el líder también escribe y comunicaciones también es analista.

El rol que asuma y las decisiones que queden registradas en la bitácora cuentan para el **componente individual**
del plan de evaluación (3 de 10 puntos). La bitácora debe decir quién tuvo cada rol.

El docente enviará **novedades** (*injects*) por el chat durante el ejercicio. Regístrelas en la línea de tiempo y
decidan qué hacer con cada una.

---

## R1 · Detección y análisis (20 min)

Las evidencias están en `lab\incidente\evidencias\`, en el orden en que la guardia las fue obteniendo:

| Archivo | Qué es |
|---|---|
| `01-alerta-grafana.txt` | La alerta que inició todo y los logs asociados |
| `02-auditoria-azure-devops.csv` | Exportación del log de auditoría de la organización (horas en UTC) |
| `03-pr-1287.diff` | El pull request que llegó a `main` |
| `04-pipeline-20261206.1.log` | El log de la ejecución que desplegó el cambio |
| `05-indicadores.md` | Indicadores de compromiso (IOC) conocidos |

Para leer la auditoría en PowerShell, con la hora de Lima:

```powershell
$aud = Import-Csv lab\incidente\evidencias\02-auditoria-azure-devops.csv |
  Select-Object @{n='Lima';e={([datetime]$_.FechaUTC).ToUniversalTime().AddHours(-5).ToString('ddd dd HH:mm')}}, *
$aud | Format-Table Lima, Actor, IP, Autenticacion, Accion -AutoSize
$aud | Where-Object IP -eq '203.0.113.77' | Format-List Lima, Accion, Detalle
```

Respondan en la bitácora:

1. **Línea de tiempo** en hora de Lima, desde el primer evento relevante hasta la detección.
2. **Vector de entrada:** ¿cómo entró el atacante? ¿Qué credencial usó y desde cuándo existía?
3. **Qué hizo para no ser visto** y **cómo se aseguró de volver**.
4. **Alcance:** ¿qué secretos quedaron expuestos? ¿Qué llegó a producción? ¿Qué puede hacer el atacante con lo que
   obtuvo de la IP `169.254.169.254`?
5. **Severidad** (crítica, alta, media, baja) y por qué.
6. **Tiempo hasta detectar:** desde el primer acceso del atacante hasta que alguien miró la alerta.

---

## R2 · Contención (15 min)

Primero decidan **qué** contener y **en qué orden**: complete la tabla antes de tocar nada.

| Orden | Acción | ¿Por qué en este orden? | Riesgo de hacerla | Riesgo de no hacerla |
|---|---|---|---|---|
| | | | | |

Después, quien tiene el rol de **Plataforma** ejecuta en **su propia** organización de Azure DevOps (es la práctica
de lo que haría en producción) y anota la hora de cada acción:

1. **Revocar el PAT** `incidente-simulado`: *User settings → Personal access tokens → Revoke*. Ejecute esta prueba **antes** de revocar (debe decir
   «EL PAT SIGUE ACTIVO») y **después** (debe decir «Revocado: HTTP 401»):
   ```powershell
   $pat = '<valor del PAT>'; $org = 'https://dev.azure.com/<su-organizacion>'
   $h = @{ Authorization = 'Basic ' + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$pat")) }
   try {
     $r = Invoke-RestMethod "$org/_apis/git/repositories?api-version=7.1" -Headers $h
     if ($r.PSObject.Properties.Name -contains 'value') { 'EL PAT SIGUE ACTIVO' } else { 'El PAT ya no autentica' }
   } catch { "Revocado: HTTP $($_.Exception.Response.StatusCode.value__)" }
   ```
2. **Deshabilitar el pipeline** `seguridad`: *Pipelines → seguridad → ⋯ → Settings → Disabled*.
3. **Rotar un secreto:** en *Library → sonarqube*, reemplace `SONAR_TOKEN` (genere uno nuevo en SonarQube si lo
   tiene encendido; si no, cambie el valor) y anote en la descripción del grupo `rotado <fecha> · incidente`.
4. **Revisar las políticas de `main`:** revisores mínimos, build validation y quién puede saltarlas
   (*Project settings → Repositories → Policies*). Capture el estado.
5. **Comprobaciones del environment:** agregue *Approvals* al environment de despliegue que usa (por ejemplo
   `andes-iac` de la sesión 6).

En producción, además (no se ejecuta en el laboratorio, pero va en la tabla): revocar **todos** los PAT del usuario
afectado, bloquear su cuenta en Microsoft Entra ID, aislar el agente autohospedado, bloquear los dominios IOC en la
salida a Internet y escalar al equipo de nube por lo obtenido de la IP de metadatos.

---

## R3 · Erradicación y recuperación (10 min)

```powershell
.\lab\incidente\buscar-ioc.ps1
```

El script revisa su copia del repositorio, la caché de NuGet, las imágenes de Docker y el agente del curso. En su
equipo debería salir **LIMPIO**. Respondan:

1. ¿Qué hay que hacer con el commit `9f3c2e1`, con `nuget.config` y con el paquete `Newtonsft.Json.Extensions`?
   Escriban los comandos (`git revert`, limpieza de cachés, etc.).
2. El agente es **autohospedado** y el log dice que dejó un archivo en su disco. ¿Lo limpian o lo reemplazan? ¿Por qué?
3. ¿Cómo vuelven a dejar en producción una imagen de `notifications` **confiable**? ¿Qué hacen con la imagen
   `sha256:4be1c0ffee…` del ACR?
4. ¿En qué momento rotan los secretos: antes o después de eliminar la persistencia del agente? ¿Qué pasa si lo hacen
   al revés?
5. ¿Qué condiciones deben cumplirse para volver a habilitar el pipeline?

---

## R4 · Post-mortem sin culpables (20 min)

1. En la **Wiki** de su proyecto, cree la página `Incidentes/2026-12-06 Telemetría de compilación` a partir de
   `lab\incidente\plantilla-postmortem.md`. Complete todas las secciones con lo de R1 a R3.
2. En **Boards**, cree al menos **tres** work items con la etiqueta `postmortem`, uno de cada tipo:
   - **Prevenir** (que no vuelva a entrar)
   - **Detectar** (que se vea antes)
   - **Responder** (que se contenga más rápido)
3. Enlace los work items desde la sección 7 de la página (`#<id>` en la Wiki crea el enlace).

Pista: revisen qué controles de las sesiones 4 a 8 habrían cortado la cadena en cada paso. Al menos una acción debe
ser **automática**, no una política escrita.

---

## Presentación (15 min, 3 minutos por equipo)

1. La línea de tiempo en una frase por hora.
2. La primera acción de contención que eligieron y por qué.
3. La acción de mejora que más reduce el riesgo.

## Entregable

1. Bitácora del equipo con la línea de tiempo y las decisiones (con hora).
2. Captura del PAT revocado, el pipeline deshabilitado y el grupo de variables rotado.
3. Enlace a la página de post-mortem en la Wiki.
4. Enlaces a los tres work items en Boards.

## En la pausa, antes de la sesión 10

- Vuelva a habilitar el pipeline `seguridad`: la demo de la sesión 10 muestra sus ejecuciones.
- Si en R2 reemplazó `SONAR_TOKEN` por un valor ficticio, ponga de nuevo un token válido.
- Cree un PAT nuevo solo si de verdad lo usa, con el alcance mínimo y vencimiento corto.

## Problemas frecuentes

| Problema | Salida |
|---|---|
| `Import-Csv` muestra caracteres raros | El archivo es UTF-8 con BOM; en PowerShell 5.1 agregue `-Encoding UTF8` |
| No veo *Personal access tokens* | La organización puede tener restringida la creación de PAT por política. Use una cuenta con permiso o pida al docente |
| No puedo deshabilitar el pipeline | Necesita el permiso *Edit build pipeline*: pídaselo al administrador del proyecto |
| `buscar-ioc.ps1` no se ejecuta | `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass` en esa ventana |
| La página de la Wiki no aparece | Si el proyecto no tiene Wiki, cree la *Project wiki* primero (*Overview → Wiki → Create project wiki*) |
