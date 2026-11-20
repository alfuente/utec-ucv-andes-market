#!/usr/bin/env python3
"""Prepara los reportes SARIF de las capas para importarlos en SonarQube (sonar.sarifReportPaths).

SonarQube solo acepta un issue externo si apunta a un archivo del análisis y a líneas que existen. Las
herramientas escriben rutas distintas (/src/..., file:///src/..., rutas relativas, nombres de imagen), así que
este script:
  1. deja cada ruta relativa a la raíz del repo (quita file://, /src/, ./);
  2. si la ruta no existe, la busca por nombre de archivo dentro del repo;
  3. si sigue sin existir (por ejemplo, un hallazgo de una imagen), usa el «archivo ancla» indicado
     (el Dockerfile de esa imagen) o descarta el hallazgo y lo informa;
  4. ajusta las líneas al largo real del archivo y quita las columnas;
  5. completa los campos obligatorios (nombre de la herramienta, ruleId, mensaje).

Uso:
  sarif-a-sonar.py --repo <raíz del repo> --salida <carpeta> [--ancla patron=archivo ...] reporte.sarif ...
  --ancla trivy-imagen-web=src/Web/Dockerfile  → los hallazgos de trivy-imagen-web.sarif sin archivo van al Dockerfile
  --solo-error trivy-imagen                     → de esos reportes solo pasan los de nivel error (críticos y altos)

Escribe un SARIF por reporte en --salida y un resumen en la consola.
(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
"""
import argparse
import json
import os
import sys
from urllib.parse import unquote


def indexar(repo):
    """Mapa nombre de archivo → rutas relativas, para resolver rutas que llegan sin carpeta."""
    por_nombre = {}
    for raiz, dirs, archivos in os.walk(repo):
        dirs[:] = [d for d in dirs if d not in (".git", "bin", "obj", "node_modules", ".scannerwork", ".terraform")]
        for a in archivos:
            rel = os.path.relpath(os.path.join(raiz, a), repo).replace(os.sep, "/")
            por_nombre.setdefault(a, []).append(rel)
    return por_nombre


def limpiar(uri):
    uri = unquote(uri or "")
    for prefijo in ("file://", "/src/", "/repo/"):
        if uri.startswith(prefijo):
            uri = uri[len(prefijo):]
    while uri.startswith("./") or uri.startswith("/"):
        uri = uri[2:] if uri.startswith("./") else uri[1:]
    return uri


def resolver(uri, repo, por_nombre, base_uri=""):
    candidatos = [limpiar(uri)]
    if base_uri:
        candidatos.append(limpiar(base_uri.rstrip("/") + "/" + (uri or "")))
    for c in candidatos:
        if c and os.path.isfile(os.path.join(repo, c)):
            return c
    nombre = os.path.basename(candidatos[0]) if candidatos[0] else ""
    rutas = por_nombre.get(nombre, [])
    if len(rutas) == 1:
        return rutas[0]
    # varias coincidencias: la que comparte más carpetas finales con la ruta original
    mejor, puntaje = None, 0
    partes = candidatos[0].split("/")
    for r in rutas:
        p = r.split("/")
        n = 0
        while n < min(len(p), len(partes)) and p[-1 - n] == partes[-1 - n]:
            n += 1
        if n > puntaje:
            mejor, puntaje = r, n
    return mejor


def lineas(repo, rel, cache):
    if rel not in cache:
        try:
            with open(os.path.join(repo, rel), "rb") as f:
                cache[rel] = max(1, f.read().count(b"\n") + 1)
        except OSError:
            cache[rel] = 1
    return cache[rel]


def nivel(r, reglas):
    if r.get("level"):
        return r["level"]
    regla = reglas.get(r.get("ruleId")) or {}
    return (regla.get("defaultConfiguration") or {}).get("level", "warning")


def procesar(ruta, repo, por_nombre, ancla, salida, solo_error):
    with open(ruta, encoding="utf-8-sig") as f:
        sarif = json.load(f)
    nombre_reporte = os.path.splitext(os.path.basename(ruta))[0]
    archivo_ancla = next((a for patron, a in ancla.items() if patron in nombre_reporte), None)
    filtrar = any(p in nombre_reporte for p in solo_error)
    cache = {}
    total = movidos = descartados = 0
    for run in sarif.get("runs", []):
        driver = run.setdefault("tool", {}).setdefault("driver", {})
        driver.setdefault("name", nombre_reporte)
        bases = {k: v.get("uri", "") for k, v in (run.get("originalUriBaseIds") or {}).items()}
        reglas = {x.get("id"): x for x in driver.get("rules", []) or []}
        nuevos = []
        for r in run.get("results", []) or []:
            total += 1
            if filtrar and nivel(r, reglas) != "error":
                descartados += 1
                continue
            r.setdefault("ruleId", r.get("rule", {}).get("id") or "sin-regla")
            msg = r.setdefault("message", {})
            if not msg.get("text"):
                msg["text"] = msg.get("markdown") or r["ruleId"]
            locs = r.get("locations") or [{}]
            fis = locs[0].setdefault("physicalLocation", {})
            art = fis.setdefault("artifactLocation", {})
            rel = resolver(art.get("uri"), repo, por_nombre, bases.get(art.get("uriBaseId", ""), ""))
            if not rel and archivo_ancla and os.path.isfile(os.path.join(repo, archivo_ancla)):
                rel = archivo_ancla
                movidos += 1
                fis["region"] = {"startLine": 1}
            if not rel:
                descartados += 1
                continue
            art.clear()
            art["uri"] = rel
            maximo = lineas(repo, rel, cache)
            reg = fis.get("region") or {}
            inicio = min(max(1, int(reg.get("startLine") or 1)), maximo)
            fin = min(max(inicio, int(reg.get("endLine") or inicio)), maximo)
            fis["region"] = {"startLine": inicio, "endLine": fin}
            r["locations"] = [locs[0]]
            r.pop("relatedLocations", None)
            nuevos.append(r)
        run["results"] = nuevos
        run.pop("originalUriBaseIds", None)
    sarif["version"] = "2.1.0"
    destino = os.path.join(salida, nombre_reporte + ".sarif")
    with open(destino, "w", encoding="utf-8") as f:
        json.dump(sarif, f)
    print(f"{nombre_reporte:32s} {total:5d} hallazgos · {total - descartados:5d} a SonarQube"
          f" · {movidos:4d} anclados · {descartados:4d} descartados (sin archivo o bajo el umbral)")
    return destino


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--repo", required=True)
    p.add_argument("--salida", required=True)
    p.add_argument("--ancla", action="append", default=[], help="patron=archivo")
    p.add_argument("--solo-error", action="append", default=[], help="patron de reporte: solo nivel error (críticos/altos)")
    p.add_argument("reportes", nargs="*")
    a = p.parse_args()
    os.makedirs(a.salida, exist_ok=True)
    ancla = dict(x.split("=", 1) for x in a.ancla)
    por_nombre = indexar(a.repo)
    generados = []
    for ruta in a.reportes:
        try:
            generados.append(procesar(ruta, a.repo, por_nombre, ancla, a.salida, a.solo_error))
        except (OSError, ValueError, KeyError) as e:
            print(f"AVISO: no se pudo leer {ruta}: {e}", file=sys.stderr)
    with open(os.path.join(a.salida, "lista.txt"), "w", encoding="utf-8") as f:
        f.write(",".join(generados))


if __name__ == "__main__":
    main()
