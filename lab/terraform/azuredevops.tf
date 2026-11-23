# Andes Market · laboratorio del curso DevSecOps UCV 2026 en Azure DevOps, como código (parte Azure DevOps).
# (c) Alejandro Fuentes de la Hoz. Crea por cada proyecto: repositorio importado, grupo de variables de
# SonarQube, pipeline de seguridad, pipeline original (deshabilitado, para revisar), environment con
# aprobación y políticas de rama (PR con revisor + validación con el pipeline de seguridad).

locals {
  miembros = merge([
    for p, cfg in var.proyectos : { for m in cfg.miembros : "${p}|${m}" => { proyecto = p, correo = m } }
  ]...)
  correos = toset(flatten([for cfg in var.proyectos : cfg.miembros]))
}

# ---------------------------------------------------------------- organización
resource "azuredevops_agent_pool" "lab" {
  name           = var.pool_agentes
  auto_provision = false
  auto_update    = true
}

data "azuredevops_users" "aprobador" {
  principal_name = var.aprobador
}

resource "azuredevops_user_entitlement" "participante" {
  for_each             = local.correos
  principal_name       = each.value
  account_license_type = var.licencia_participantes
}

# ---------------------------------------------------------------- por proyecto
resource "azuredevops_project" "p" {
  for_each           = var.proyectos
  name               = each.key
  description        = "${each.value.descripcion} · Curso DevSecOps UCV 2026"
  visibility         = "private"
  version_control    = "Git"
  work_item_template = "Agile"
  features = {
    boards       = "enabled"
    repositories = "enabled"
    pipelines    = "enabled"
    testplans    = "disabled"
    artifacts    = "disabled"
  }
}

resource "azuredevops_git_repository" "andes" {
  for_each       = var.proyectos
  project_id     = azuredevops_project.p[each.key].id
  name           = "andes-market"
  default_branch = "refs/heads/main"
  initialization {
    init_type   = "Import"
    source_type = "Git"
    source_url  = var.repo_fuente_url
    username    = var.repo_fuente_usuario == "" ? null : var.repo_fuente_usuario
    password    = var.repo_fuente_token == "" ? null : var.repo_fuente_token
  }
  lifecycle {
    ignore_changes = [initialization]
  }
}

# El grupo se llamaba «defectdojo»: «moved» evita que Terraform lo borre y lo cree de nuevo.
moved {
  from = azuredevops_variable_group.defectdojo
  to   = azuredevops_variable_group.sonarqube
}

resource "azuredevops_variable_group" "sonarqube" {
  for_each     = var.proyectos
  project_id   = azuredevops_project.p[each.key].id
  name         = "sonarqube"
  description  = "Conexión del pipeline con SonarQube y estado del quality gate"
  allow_access = true

  variable {
    name  = "SONAR_URL"
    value = var.crear_vm ? "http://localhost:9000" : var.sonar_url # el agente corre en la misma VM
  }
  variable {
    name  = "SONAR_PROYECTO"
    value = each.key
  }
  variable {
    name  = "GATE_ACTIVO"
    value = var.gate_activo ? "true" : "false"
  }
  variable {
    # Los tokens los genera SonarQube: en la VM quedan en /opt/lab/sonarqube-tokens.txt. Cópielos a
    # sonar_tokens (TF_VAR_sonar_tokens) y vuelva a aplicar.
    name         = "SONAR_TOKEN"
    secret_value = lookup(var.sonar_tokens, each.key, "pendiente")
    is_secret    = true
  }
}

resource "azuredevops_agent_queue" "lab" {
  for_each      = var.proyectos
  project_id    = azuredevops_project.p[each.key].id
  agent_pool_id = azuredevops_agent_pool.lab.id
}

resource "azuredevops_build_definition" "seguridad" {
  for_each        = var.proyectos
  project_id      = azuredevops_project.p[each.key].id
  name            = "andes-seguridad"
  path            = "\\Curso"
  variable_groups = [azuredevops_variable_group.sonarqube[each.key].id]

  ci_trigger {
    use_yaml = true
  }

  repository {
    repo_type   = "TfsGit"
    repo_id     = azuredevops_git_repository.andes[each.key].id
    branch_name = "refs/heads/main"
    yml_path    = "pipelines/seguridad.yml"
  }
}

# El pipeline original de Andes Market (credenciales en claro, :latest, kubeconfig admin) queda deshabilitado:
# existe para revisarlo en clase, no para ejecutarlo.
resource "azuredevops_build_definition" "original" {
  for_each     = var.proyectos
  project_id   = azuredevops_project.p[each.key].id
  name         = "andes-original-inseguro"
  path         = "\\Curso"
  queue_status = "disabled"

  ci_trigger {
    use_yaml = true
  }

  repository {
    repo_type   = "TfsGit"
    repo_id     = azuredevops_git_repository.andes[each.key].id
    branch_name = "refs/heads/main"
    yml_path    = "pipelines/original/azure-pipelines.yml"
  }
}

resource "azuredevops_pipeline_authorization" "cola" {
  for_each    = var.proyectos
  project_id  = azuredevops_project.p[each.key].id
  resource_id = azuredevops_agent_queue.lab[each.key].id
  type        = "queue"
  pipeline_id = azuredevops_build_definition.seguridad[each.key].id
}

resource "azuredevops_environment" "lab" {
  for_each    = var.proyectos
  project_id  = azuredevops_project.p[each.key].id
  name        = "andes-lab"
  description = "Ambiente de laboratorio: requiere aprobación del docente"
}

resource "azuredevops_pipeline_authorization" "environment" {
  for_each    = var.proyectos
  project_id  = azuredevops_project.p[each.key].id
  resource_id = azuredevops_environment.lab[each.key].id
  type        = "environment"
  pipeline_id = azuredevops_build_definition.seguridad[each.key].id
}

resource "azuredevops_check_approval" "lab" {
  for_each              = var.proyectos
  project_id            = azuredevops_project.p[each.key].id
  target_resource_id    = azuredevops_environment.lab[each.key].id
  target_resource_type  = "environment"
  requester_can_approve = false
  approvers             = [one(data.azuredevops_users.aprobador.users).id]
  instructions          = "Revise los hallazgos y el quality gate en SonarQube antes de aprobar el despliegue."
  timeout               = 1440
}

resource "azuredevops_branch_policy_min_reviewers" "main" {
  for_each   = var.proyectos
  project_id = azuredevops_project.p[each.key].id
  enabled    = true
  blocking   = true

  settings {
    reviewer_count                         = 1
    submitter_can_vote                     = false
    last_pusher_cannot_approve             = true
    allow_completion_with_rejects_or_waits = false
    on_push_reset_approved_votes           = true

    scope {
      repository_id  = azuredevops_git_repository.andes[each.key].id
      repository_ref = "refs/heads/main"
      match_type     = "Exact"
    }
  }
}

resource "azuredevops_branch_policy_build_validation" "main" {
  for_each   = var.proyectos
  project_id = azuredevops_project.p[each.key].id
  enabled    = true
  blocking   = true

  settings {
    display_name        = "Pipeline de seguridad"
    build_definition_id = azuredevops_build_definition.seguridad[each.key].id
    valid_duration      = 720

    scope {
      repository_id  = azuredevops_git_repository.andes[each.key].id
      repository_ref = "refs/heads/main"
      match_type     = "Exact"
    }
  }
}

data "azuredevops_group" "colaboradores" {
  for_each   = var.proyectos
  project_id = azuredevops_project.p[each.key].id
  name       = var.grupo_colaboradores
}

resource "azuredevops_group_membership" "colaboradores" {
  for_each = { for p, cfg in var.proyectos : p => cfg if length(cfg.miembros) > 0 }
  group    = data.azuredevops_group.colaboradores[each.key].descriptor
  members  = [for m in each.value.miembros : azuredevops_user_entitlement.participante[m].descriptor]
  mode     = "add"
}
