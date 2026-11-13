# Agente propio de Azure Pipelines en un contenedor (curso DevSecOps UCV 2026)
# (c) Alejandro Fuentes de la Hoz
#
# El contenedor no trae un motor Docker propio: usa el Docker del equipo a través del socket
# (/var/run/docker.sock). Las herramientas del pipeline (Gitleaks, Semgrep, Trivy, ZAP, kind…) corren como
# contenedores hermanos en el mismo Docker del equipo.
FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive
# Dependencias del agente (libicu) y de los pasos del pipeline (git, curl, jq, python3)
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git jq python3 libicu70 gnupg \
 && rm -rf /var/lib/apt/lists/*

# Solo el cliente de Docker, con compose y buildx (el motor es el del equipo)
RUN install -m 0755 -d /etc/apt/keyrings \
 && curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc \
 && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu jammy stable" \
      > /etc/apt/sources.list.d/docker.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends docker-ce-cli docker-compose-plugin docker-buildx-plugin \
 && rm -rf /var/lib/apt/lists/*

# kind y kubectl para el stage de despliegue (clúster efímero)
ARG KIND_VERSION=v0.32.0
ARG KUBECTL_VERSION=v1.34.1
RUN ARCH="$(dpkg --print-architecture)" \
 && curl -fsSL -o /usr/local/bin/kind "https://kind.sigs.k8s.io/dl/${KIND_VERSION}/kind-linux-${ARCH}" \
 && curl -fsSL -o /usr/local/bin/kubectl "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${ARCH}/kubectl" \
 && chmod +x /usr/local/bin/kind /usr/local/bin/kubectl

# El agente se descarga al iniciar (versión vigente de su organización); corre como root dentro del contenedor
ENV AGENT_ALLOW_RUNASROOT=1
WORKDIR /azp/agent
COPY start.sh /azp/start.sh
RUN chmod +x /azp/start.sh
ENTRYPOINT ["/azp/start.sh"]
