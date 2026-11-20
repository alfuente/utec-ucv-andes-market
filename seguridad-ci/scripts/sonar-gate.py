#!/usr/bin/env python3
"""Quality gate de SonarQube con la misma lógica que gate.py.

Lee .scannerwork/report-task.txt, espera a que SonarQube termine de procesar el análisis y consulta el
estado del quality gate del proyecto:
  - con GATE=1 → falla el paso si el quality gate quedó en ERROR;
  - con GATE=0 → solo advierte que habría bloqueado (modo observación).

Usa SONAR_URL y SONAR_TOKEN (variables del grupo «sonarqube»). La URL que escribe el scanner puede ser
distinta de la que ve el agente; por eso se usa SONAR_URL y no la del archivo.
Uso: sonar-gate.py <ruta a report-task.txt>
(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
"""
import base64
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

ACTIVO = os.environ.get("GATE", "0") == "1"


def aviso(tipo, texto):
    print(f"##vso[task.logissue type={tipo}]{texto}")


def salir_sin_evidencia(texto):
    aviso("error" if ACTIVO else "warning", texto)
    sys.exit(1 if ACTIVO else 0)


def api(ruta, params):
    url = os.environ["SONAR_URL"].rstrip("/") + ruta + "?" + urllib.parse.urlencode(params)
    token = base64.b64encode((os.environ["SONAR_TOKEN"] + ":").encode()).decode()
    req = urllib.request.Request(url, headers={"Authorization": "Basic " + token})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)


def main():
    if not os.environ.get("SONAR_URL") or not os.environ.get("SONAR_TOKEN"):
        print("Sin SONAR_URL o SONAR_TOKEN: no hay quality gate de SonarQube que evaluar.")
        return
    try:
        with open(sys.argv[1], encoding="utf-8") as f:
            tarea = dict(l.strip().split("=", 1) for l in f if "=" in l)
    except OSError:
        salir_sin_evidencia("No existe report-task.txt: el análisis de SonarQube no terminó.")
    print("Panel del proyecto: " + tarea.get("dashboardUrl", "?"))
    analisis = None
    try:
        analisis = esperar_analisis(tarea)
        estado = api("/api/qualitygates/project_status", {"analysisId": analisis})["projectStatus"]
    except urllib.error.HTTPError as e:
        salir_sin_evidencia(f"SonarQube respondió {e.code} al consultar el quality gate: revise SONAR_URL y "
                            "los permisos del token (necesita ver el proyecto).")
    except (urllib.error.URLError, OSError) as e:
        salir_sin_evidencia(f"No se pudo conectar con SonarQube en {os.environ['SONAR_URL']}: {e}")
    informar(estado)


def esperar_analisis(tarea):
    for _ in range(60):                                   # hasta 5 minutos
        t = api("/api/ce/task", {"id": tarea["ceTaskId"]})["task"]
        if t["status"] in ("SUCCESS", "FAILED", "CANCELED"):
            if t["status"] != "SUCCESS":
                salir_sin_evidencia(f"SonarQube no pudo procesar el análisis ({t['status']}).")
            return t.get("analysisId")
        time.sleep(5)
    salir_sin_evidencia("SonarQube no terminó de procesar el análisis a tiempo.")


def informar(estado):
    print(f"Quality gate · SonarQube: {estado['status']} · gate {'ACTIVO' if ACTIVO else 'en observación'}")
    for c in estado.get("conditions", []):
        marca = "FALLA" if c.get("status") == "ERROR" else "ok"
        print(f"  - [{marca}] {c.get('metricKey')} {c.get('comparator')} {c.get('errorThreshold')} · valor actual {c.get('actualValue')}")
    if estado["status"] == "ERROR":
        if ACTIVO:
            aviso("error", "Quality gate de SonarQube en ERROR. Corrija o registre la excepción en SonarQube con su justificación.")
            sys.exit(1)
        aviso("warning", "Con el gate activo, SonarQube habría detenido el pipeline (quality gate en ERROR).")


if __name__ == "__main__":
    main()
