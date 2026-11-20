#!/usr/bin/env python3
"""Quality gate del pipeline de seguridad de Andes Market.

Lee el reporte de una herramienta, cuenta los hallazgos bloqueantes (críticos y altos) y:
  - con GATE=1  → falla el paso si hay alguno (el pipeline se rompe);
  - con GATE=0  → solo advierte cuántos habrían bloqueado (modo observación).

Uso: gate.py <herramienta> <reporte>
Herramientas: gitleaks | semgrep | trivy | trivy-config | hadolint | zap | checkov

Criterio de "bloqueante" por herramienta:
  gitleaks      todo secreto detectado
  semgrep       severidad ERROR (o HIGH/CRITICAL en el formato nuevo)
  trivy         vulnerabilidades HIGH o CRITICAL que tienen versión corregida
  trivy-config  configuraciones inseguras HIGH o CRITICAL (IaC, Kubernetes, Dockerfile)
  hadolint      nivel error
  zap           alertas de riesgo alto (riskcode 3)
  checkov       checks fallidos de la lista CHECKOV_BLOQUEANTES (IDs separados por coma);
                si la lista está vacía, todo check fallido (Checkov sin API key no trae severidad)

Las excepciones se gestionan en la herramienta, con fecha y responsable (.gitleaksignore,
comentario nosemgrep con justificación, .trivyignore con exp:AAAA-MM-DD) y se registran
como riesgo aceptado en la planilla de amenazas.
(c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
"""
import json
import os
import sys


def cargar(ruta):
    """Sin reporte no hay evidencia: con el gate activo se falla cerrado (no se asume que está todo bien)."""
    try:
        with open(ruta, encoding="utf-8") as f:
            return json.load(f)
    except (FileNotFoundError, json.JSONDecodeError):
        activo = os.environ.get("GATE", "0") == "1"
        tipo = "error" if activo else "warning"
        print(f"##vso[task.logissue type={tipo}]No hay reporte válido en {ruta}: la herramienta no terminó bien.")
        sys.exit(1 if activo else 0)


def gitleaks(d):
    return [f"{x.get('RuleID')} · {x.get('File')}:{x.get('StartLine')}" for x in (d or [])]


def semgrep(d):
    altos = {"ERROR", "HIGH", "CRITICAL"}
    return [f"{r['extra'].get('severity')} · {r.get('check_id', '').split('.')[-1]} · {r.get('path')}:{r['start']['line']}"
            for r in d.get("results", []) if str(r.get("extra", {}).get("severity", "")).upper() in altos]


def trivy(d):
    out = []
    for res in d.get("Results", []) or []:
        for v in res.get("Vulnerabilities", []) or []:
            if v.get("Severity") in ("HIGH", "CRITICAL") and v.get("FixedVersion"):
                out.append(f"{v['Severity']} · {v.get('VulnerabilityID')} · {v.get('PkgName')} {v.get('InstalledVersion')} → {v.get('FixedVersion')} · {res.get('Target')}")
    return sorted(set(out))


def trivy_config(d):
    out = []
    for res in d.get("Results", []) or []:
        for m in res.get("Misconfigurations", []) or []:
            if m.get("Severity") in ("HIGH", "CRITICAL") and m.get("Status", "FAIL") == "FAIL":
                out.append(f"{m['Severity']} · {m.get('ID')} · {m.get('Title')} · {res.get('Target')}")
    return out


def hadolint(d):
    return [f"{x.get('code')} · {x.get('file')}:{x.get('line')} · {x.get('message')}" for x in (d or []) if x.get("level") == "error"]


def zap(d):
    out = []
    for site in d.get("site", []) or []:
        for a in site.get("alerts", []) or []:
            if str(a.get("riskcode")) == "3":
                out.append(f"ALTO · {a.get('alert')} · {a.get('count', '?')} instancias")
    return out


def checkov(d):
    lista = {x.strip() for x in os.environ.get("CHECKOV_BLOQUEANTES", "").split(",") if x.strip()}
    out = []
    for bloque in (d if isinstance(d, list) else [d]):
        for c in (bloque or {}).get("results", {}).get("failed_checks", []) or []:
            if not lista or c.get("check_id") in lista:
                out.append(f"{c.get('check_id')} · {c.get('check_name')} · {c.get('repo_file_path') or c.get('file_path')}:{(c.get('file_line_range') or ['?'])[0]}")
    return sorted(set(out))


def main():
    herramienta, ruta = sys.argv[1], sys.argv[2]
    funciones = {"gitleaks": gitleaks, "semgrep": semgrep, "trivy": trivy, "trivy-config": trivy_config,
                 "hadolint": hadolint, "zap": zap, "checkov": checkov}
    bloqueantes = funciones[herramienta](cargar(ruta))
    activo = os.environ.get("GATE", "0") == "1"
    print(f"Quality gate · {herramienta}: {len(bloqueantes)} hallazgos críticos/altos · gate {'ACTIVO' if activo else 'en observación'}")
    for b in bloqueantes[:40]:
        print("  - " + b)
    if len(bloqueantes) > 40:
        print(f"  ... y {len(bloqueantes) - 40} más (ver el reporte o SonarQube)")
    if bloqueantes and activo:
        print(f"##vso[task.logissue type=error]Quality gate {herramienta}: {len(bloqueantes)} hallazgos críticos o altos. Corrija o registre una excepción aprobada.")
        sys.exit(1)
    if bloqueantes:
        print(f"##vso[task.logissue type=warning]Con el gate activo, {herramienta} habría detenido el pipeline ({len(bloqueantes)} hallazgos).")


if __name__ == "__main__":
    main()
