variable "version_lambda" {
  description = "Version of lambada function"
  type        = string
  default     = "0.0.1"
}

variable "version_lambda_suffix" {
  description = "Suffix to add in version of lambada function"
  type        = string
  default     = ""
}

variable "parameters" {
  description = "Lamba parameters to be passed to the module. The function_name should be converted to <tags.product>-<tags.environment>-<tags.project>-<value_of_function_name>. Optional function_name_override sets the exact AWS function name instead (e.g. to adopt an existing lambda)."
  type        = any
  default = {
    function_name       = "",
    handler             = "",
    runtime             = "",
    timeout             = 3,
    source_path         = null,
    build_in_docker     = false,
    docker_image        = "",
    publish             = false,
    allowed_triggers    = {},
    create_sam_metadata = false
  }
}

variable "allowed_triggers" {
  description = "Allowed triggers to add the lambda"
  type        = any
  default     = {}
}

variable "lambdas_permissions" {
  description = "Permissions to add to the lambda"
  type        = any
  default     = {}
}

locals {
  function_name             = try(var.parameters.function_name, "")
  handler                   = try(var.parameters.handler, "")
  runtime                   = try(var.parameters.runtime, "")
  timeout                   = try(var.parameters.timeout, 3)
  memory_size               = try(var.parameters.memory_size, 128)
  ephemeral_storage_size    = try(var.parameters.ephemeral_storage_size, 512)
  source_path               = try(var.parameters.source_path, null)
  build_in_docker           = try(var.parameters.build_in_docker, false)
  docker_image              = try(var.parameters.docker_image, "")
  docker_additional_options = try(var.parameters.docker_additional_options, [])
  publish                   = try(var.parameters.publish, false)
  environment_variables     = try(var.parameters.environment_variables, {})
  allowed_triggers          = try(var.parameters.allowed_triggers, {})
  create_sam_metadata       = try(var.parameters.create_sam_metadata, false)
  layers                    = try(var.parameters.layers, [])
  layers_custom             = try(var.parameters.layers_custom, {})
  store_on_s3               = try(var.parameters.store_on_s3, false)
  s3_create_bucket          = try(var.parameters.s3_create_bucket, false)
  s3_acl                    = try(var.parameters.s3_acl, "private")
  s3_bucket                 = try(var.parameters.s3_bucket, null)
  s3_existing_package       = try(var.parameters.s3_existing_package, null)
  s3_prefix                 = try(var.parameters.s3_prefix, "${local.resource_name}/")
  s3_kms_key_id             = try(var.parameters.s3_kms_key_id, null)
  s3_server_side_encryption = try(var.parameters.s3_server_side_encryption, null)
  s3_object_storage_class   = try(var.parameters.s3_object_storage_class, "ONEZONE_IA")
  # El modulo publico crea ADEMAS un aws_lambda_permission atado a la version
  # publicada concreta (qualifier = version numerica): como publish=true hace
  # que CUALQUIER cambio (incluida una var de entorno como DD_VERSION) publique
  # una version nueva, ese permiso se reemplaza en cada deploy aunque nada mas
  # cambie. Ningun sitio de este codebase invoca por ARN cualificada (API
  # Gateway usa siempre lambda_function_invoke_arn, la version sin cualificar;
  # SQS no necesita permiso de recurso en absoluto), asi que ese permiso
  # "current version" no lo usa nadie - solo genera reemplazos de mas. La
  # invocacion real sigue funcionando via create_unqualified_alias_allowed_triggers
  # (true por defecto en el modulo), que no se toca aqui.
  create_current_version_allowed_triggers = try(var.parameters.create_current_version_allowed_triggers, false)
  # El permiso de invocacion real va contra la ARN sin cualificar, asi que no
  # depende de la version publicada: se crea en el primer apply y no se vuelve
  # a tocar aunque la lambda se actualice. Se fija explicitamente en vez de
  # confiar en el default del modulo publico, para que una futura subida de
  # version no pueda dejar a las lambdas sin permisos en silencio.
  create_unqualified_alias_allowed_triggers = try(var.parameters.create_unqualified_alias_allowed_triggers, true)
  cloudwatch_logs_log_group_class           = try(var.parameters.cloudwatch_logs_log_group_class, null)

  # NIST 800-53 r5, control AU-11 (retencion de registros de auditoria): los
  # logs tienen que conservarse un minimo definido. En Netex son 365 dias.
  #
  # Se aplica como SUELO y no como valor fijo: un proyecto puede pedir mas
  # retencion, o 0, que en CloudWatch significa no expirar nunca y por tanto
  # tambien cumple. Lo que no puede es pedir menos; si lo hace, se eleva a 365
  # en silencio en vez de fallar, porque el objetivo es que no haya forma de
  # quedarse por debajo del minimo ni por descuido ni a proposito.
  #
  # Este default existia en la linea heredada de GitLab y se perdio al migrar:
  # main nunca lo tuvo, asi que desde que las tags flotantes pasaron a servir
  # el contenido de main (2026-10-07) los modulos devolvian null. Detectado al
  # revisar los planes del salto de provider: 61 log groups en 8 repos tenian
  # un "retention_in_days = 365 -> 0" pendiente de aplicarse.
  retencion_pedida = try(var.parameters.cloudwatch_logs_retention_in_days, null)
  cloudwatch_logs_retention_in_days = (
    local.retencion_pedida == null ? 365 :
    local.retencion_pedida == 0 ? 0 :
    max(local.retencion_pedida, 365)
  )
}

variable "tags" {
  description = "Default tags of resources to add"
  type = object({
    project     = string
    product     = string
    terraform   = string
    environment = string
    samtemplate = string
  })

  default = {
    project     = null
    product     = null
    terraform   = null
    environment = null
    samtemplate = null
  }
}

variable "policy_statements" {
  description = "Policies statetements with permissions to add to the lambda function role"
  type        = any
  default     = {}
}

variable "add_secrets_layer" {
  description = "Enable AWS secrets layer"
  type        = bool
  default     = false
}

variable "add_datadog_layer" {
  description = "Enable Datadog layer"
  type        = bool
  default     = false
}

variable "datadog_wrapper_handler" {
  description = "Use the Datadog handler wrapper so the tracer instruments the function"
  type        = bool
  default     = false
}

variable "datadog_wrapper_handler_environments" {
  description = "Environments where the Datadog handler wrapper is used without setting datadog_wrapper_handler"
  type        = list(string)
  default     = ["des", "pre", "sandbox", "pro"]
}

variable "vpc_security_group_ids" {
  description = "Vpc security group id for lambda functions"
  type        = list(string)
  default     = null
}
variable "vpc_subnet_ids" {
  description = "Vpc subnet id for lambda functions"
  type        = list(string)
  default     = null
}

variable "source_bucket_force_destroy" {
  description = "Permite borrar el bucket de fuentes de la lambda aunque conserve zips o versiones antiguas. True por defecto: solo contiene artefactos que terraform regenera. Ponlo a false si en ese bucket se guarda algo mas."
  type        = bool
  default     = true
}
