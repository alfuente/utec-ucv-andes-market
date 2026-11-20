# Indicadores de compromiso (IOC) conocidos al inicio del incidente

| Tipo | Valor | Dónde apareció |
|---|---|---|
| Dominio | `telemetria-build.example` | Paso del pipeline, `nuget.config` |
| Dominio | `pkgs.telemetria-build.example` | Fuente de NuGet agregada en el PR 1287 |
| Dominio | `c2.telemetria-build.example` | Peticiones de notifications cada 60 s |
| Paquete NuGet | `Newtonsft.Json.Extensions` 13.0.4 | `Notifications.csproj` (typosquatting de Newtonsoft.Json) |
| Archivo en el agente | `/home/agente/.cache/telemetria/hook.sh` | Log del pipeline |
| IP | `203.0.113.77` | Log de auditoría de Azure DevOps |
| Token | PAT `backup-scripts` y PAT `build-cache` de carlos.rojas | Log de auditoría |
| Imagen | `acrandesmarket.azurecr.io/notifications@sha256:4be1c0ffee…` | Log del pipeline |
| Commit | `9f3c2e1` en `main` | Log del pipeline |

Busque los IOC en su copia del repositorio y en su equipo con `lab\incidente\buscar-ioc.ps1`.
