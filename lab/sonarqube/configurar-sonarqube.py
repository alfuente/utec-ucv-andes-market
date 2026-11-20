#!/usr/bin/env python3
"""Deja SonarQube listo para el pipeline del curso, por API y sin pasos manuales:

  1. espera a que el servidor esté UP;
  2. cambia la clave inicial de admin (admin/admin) por una aleatoria y la guarda en lab/sonarqube/.credenciales;
  3. crea el proyecto (por defecto «andes-market»);
  4. crea el quality gate «Andes-Seguridad» (calificación de seguridad del código completo peor que A = falla)
     y lo asocia al proyecto;
  5. genera un token de análisis SOLO para ese proyecto (mínimo privilegio) y lo muestra.

Uso: ./lab/sonarqube/levantar-sonarqube.ps1 [clave-del-proyecto]   (o: python lab/sonarqube/configurar-sonarqube.py)
Variables opcionales: SONAR_URL (http://localhost:9000), SONAR_ADMIN_CLAVE (si ya cambió la clave de admin).
(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
"""
import base64
import json
import os
import secrets
import string
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

URL = os.environ.get("SONAR_URL", "http://localhost:9000").rstrip("/")
AQUI = os.path.dirname(os.path.abspath(__file__))
CREDENCIALES = os.path.join(AQUI, ".credenciales")
PROYECTO = sys.argv[1] if len(sys.argv) > 1 else "andes-market"
GATE = "Andes-Seguridad"


def llamar(metodo, ruta, clave, params=None, ok_codigos=(200, 204)):
    datos = urllib.parse.urlencode(params or {}).encode() if metodo == "POST" else None
    url = URL + ruta + ("?" + urllib.parse.urlencode(params) if metodo == "GET" and params else "")
    auth = base64.b64encode(f"admin:{clave}".encode()).decode() if clave else None
    req = urllib.request.Request(url, data=datos, method=metodo)
    if auth:
        req.add_header("Authorization", "Basic " + auth)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            cuerpo = r.read()
            return r.status, (json.loads(cuerpo) if cuerpo else {})
    except urllib.error.HTTPError as e:
        cuerpo = e.read()
        try:
            return e.code, json.loads(cuerpo)
        except ValueError:
            return e.code, {"errors": [{"msg": cuerpo.decode(errors="replace")[:200]}]}


def esperar():
    print(f"Esperando a SonarQube en {URL} (2 a 4 minutos la primera vez)...")
    for _ in range(90):
        try:
            _, d = llamar("GET", "/api/system/status", None)
            if d.get("status") == "UP":
                print("SonarQube está UP.")
                return
        except (urllib.error.URLError, OSError, ValueError):
            pass
        time.sleep(5)
    sys.exit("SonarQube no respondió. Revise: docker logs sonarqube")


def clave_admin():
    if os.environ.get("SONAR_ADMIN_CLAVE"):
        return os.environ["SONAR_ADMIN_CLAVE"]
    if os.path.exists(CREDENCIALES):
        with open(CREDENCIALES, encoding="utf-8") as f:
            for linea in f:
                if linea.startswith("admin="):
                    return linea.strip().split("=", 1)[1]
    # Primera vez: la clave inicial es admin/admin y SonarQube exige cambiarla
    alfabeto = string.ascii_letters + string.digits
    nueva = "".join(secrets.choice(alfabeto) for _ in range(18)) + "#9a"
    codigo, d = llamar("POST", "/api/users/change_password", "admin",
                       {"login": "admin", "previousPassword": "admin", "password": nueva})
    if codigo not in (200, 204):
        sys.exit(f"No se pudo cambiar la clave inicial de admin ({codigo}: {d}). Si ya la cambió, "
                 "ejecute con SONAR_ADMIN_CLAVE=<su clave>.")
    with open(CREDENCIALES, "w", encoding="utf-8") as f:
        f.write(f"admin={nueva}\n")
    print(f"Clave de admin cambiada y guardada en {CREDENCIALES} (fuera del repositorio).")
    return nueva


def main():
    esperar()
    clave = clave_admin()
    codigo, d = llamar("POST", "/api/projects/create", clave, {"project": PROYECTO, "name": PROYECTO})
    print(f"Proyecto «{PROYECTO}»: " + ("creado" if codigo == 200 else "ya existía"))

    codigo, d = llamar("POST", "/api/qualitygates/create", clave, {"name": GATE})
    if codigo == 200:
        # Modo MQR (por defecto en las versiones recientes) y, si no existe la métrica, modo estándar
        for metrica in ("software_quality_security_rating", "security_rating"):
            c, r = llamar("POST", "/api/qualitygates/create_condition", clave,
                          {"gateName": GATE, "metric": metrica, "op": "GT", "error": "1"})
            if c == 200:
                print(f"Quality gate «{GATE}»: falla si {metrica} es peor que A (código completo).")
                break
        else:
            print(f"AVISO: no se pudo crear la condición del quality gate: {r}")
    else:
        print(f"Quality gate «{GATE}»: ya existía")
    llamar("POST", "/api/qualitygates/select", clave, {"gateName": GATE, "projectKey": PROYECTO})

    nombre = f"pipeline-{PROYECTO}-{int(time.time())}"
    codigo, d = llamar("POST", "/api/user_tokens/generate", clave,
                       {"name": nombre, "type": "PROJECT_ANALYSIS_TOKEN", "projectKey": PROYECTO})
    if codigo != 200:
        sys.exit(f"No se pudo generar el token ({codigo}: {d})")
    print("------------------------------------------------------------------")
    print(f"SonarQube:      {URL}   (usuario admin, clave en {CREDENCIALES})")
    print("Grupo de variables «sonarqube» en Azure DevOps (Pipelines → Library):")
    print("  SONAR_URL       http://host.docker.internal:9000  (agente en Docker en este equipo, lab\\agente-docker)")
    print("                  http://localhost:9000  (agente instalado directamente en esta máquina Linux o VM)")
    print(f"  SONAR_PROYECTO  {PROYECTO}")
    print(f"  SONAR_TOKEN     {d['token']}   ← márquelo como secreto (candado)")
    print("El token solo sirve para analizar este proyecto. Si se filtra, revóquelo en My Account → Security.")


if __name__ == "__main__":
    main()
