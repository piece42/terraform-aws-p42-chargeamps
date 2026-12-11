variable "tags" {
  type        = map(string)
  description = "Common tags"
  default     = {}
}

variable "eventbus" {
  type        = string
  description = "Eventbus name"
}

variable "artifact_bucket" {
  type        = string
  description = "Artifact bucket"
}

variable "swagger_bucket_name" {
  type        = string
  description = "Name of bucket where swagger file shall be stored."
  default     = ""
}

variable "controlpanel_bucket_name" {
  type        = string
  description = "Name of the Control Panel plugin bucket where plugin.js is uploaded"
  default     = ""
}

variable "authorizer" {
  type        = string
  description = "Authorizer"
  default     = "cognito-userpool"
}

variable "issuer" {
  type        = string
  description = "Issuer"
}

variable "audience" {
  type        = string
  description = "Audience"
}

variable "domain_id" {
  type        = string
  description = "Domain ID for the API, created by cognito module (probably)"
}

variable "certificate_arn" {
  type        = string
  description = "Certificate ARN, created by cognito module (probably)"
}

variable "domain_name" {
  type        = string
  description = "Domain name for the API, created by cognito module (probably)"
}

variable "chargeamps_api_key_parameter_name" {
  type        = string
  description = "SSM SecureString parameter name for the Charge Amps External API key. Must match ChargeAmpsConfigLoader.DefaultApiKeyParameterName in lambda-cs-p42-chargeamps, which hardcodes this same path as a constant — there is no env var or other override wired to the Lambdas, so changing this away from its default also requires changing the constant in code, in the same deploy. (The per-login credentials and tokens: see accounts.tf.)"
  default     = "/pal/chargeamps/api-key"
}

variable "chargeamps_base_url_parameter_name" {
  type        = string
  description = "SSM parameter name for the Charge Amps External API base URL. Must match ChargeAmpsConfigLoader.DefaultBaseUrlParameterName (see chargeamps_api_key_parameter_name's description for why)."
  default     = "/pal/chargeamps/base-url"
}

variable "chargeamps_base_url" {
  type        = string
  description = "Charge Amps External API base URL, seeded into SSM on first deploy only (see ssm.tf's lifecycle.ignore_changes) — the Control Panel's Configuration tab can change it afterwards without a redeploy."
  default     = "https://eapi.charge.space/"
}

variable "chargeamps_api_time_zone_parameter_name" {
  type        = string
  description = "SSM parameter name for the time zone of Charge Amps timestamps without a UTC offset. Must match ChargeAmpsConfigLoader.DefaultApiTimeZoneParameterName (see chargeamps_api_key_parameter_name's description for why)."
  default     = "/pal/chargeamps/api-time-zone"
}

variable "chargeamps_api_time_zone" {
  type        = string
  description = "IANA time zone (e.g. UTC or Europe/Stockholm) that Charge Amps timestamps without a UTC offset are in, and that session query parameters are written in. Not documented by Charge Amps — verify against the first real data. Seeded into SSM on first deploy only."
  default     = "UTC"
}

variable "chargeamps_synthetic_metrics_interval_minutes" {
  type        = number
  description = "Spacing, in minutes, of the synthetic meter readings that GET /chargepoints/{id}/metrics?sessions=true makes from sessions. Should match how often readings are really polled (chargeamps_poll_interval_minutes). Seeded into SSM on first deploy only (/pal/chargeamps/synthetic-metrics-interval-minutes) — the Control Panel's Configuration tab can change it afterwards without a redeploy."
  default     = 15

  validation {
    condition     = var.chargeamps_synthetic_metrics_interval_minutes >= 1 && var.chargeamps_synthetic_metrics_interval_minutes <= 60 && floor(var.chargeamps_synthetic_metrics_interval_minutes) == var.chargeamps_synthetic_metrics_interval_minutes
    error_message = "chargeamps_synthetic_metrics_interval_minutes must be a whole number of minutes from 1 to 60."
  }
}

variable "chargeamps_synthetic_night_charging_power_kw" {
  type        = number
  description = "Lowest power, in kW, a charger is assumed to deliver in a night session (starts after 22:00 and ends by 08:00, Europe/Stockholm time) in the synthetic meter readings and status changes that GET /chargepoints/{id}/metrics and /statuschanges make from sessions with sessions=true. A night session is assumed to charge at max(its average power, this power) from its start until its energy is delivered, and then idle until the cable is disconnected; every other session is spread over its whole length. Seeded into SSM on first deploy only (/pal/chargeamps/synthetic-night-charging-power-kw) — the Control Panel's Configuration tab can change it afterwards without a redeploy."
  default     = 7

  validation {
    condition     = var.chargeamps_synthetic_night_charging_power_kw > 0 && var.chargeamps_synthetic_night_charging_power_kw <= 25
    error_message = "chargeamps_synthetic_night_charging_power_kw must be more than 0 and at most 25 (kW)."
  }
}

variable "chargeamps_default_retention_days_parameter_name" {
  type        = string
  description = "SSM parameter name for the default retention. Must match ChargeAmpsConfigLoader.DefaultRetentionDaysParameterName."
  default     = "/pal/chargeamps/default-retention-days"
}

variable "chargeamps_default_retention_days" {
  type        = number
  description = "Days that a new login's data is kept, counted from the data's own time. Seeded into SSM on first deploy only."
  default     = 90

  validation {
    condition     = var.chargeamps_default_retention_days >= 1 && var.chargeamps_default_retention_days <= 3650 && floor(var.chargeamps_default_retention_days) == var.chargeamps_default_retention_days
    error_message = "chargeamps_default_retention_days must be a whole number from 1 to 3650."
  }
}

variable "chargeamps_poll_interval_minutes" {
  type        = number
  description = "How often every login is polled: 5, 10 or 15 minutes."
  default     = 15

  validation {
    condition     = contains([5, 10, 15], var.chargeamps_poll_interval_minutes)
    error_message = "chargeamps_poll_interval_minutes must be 5, 10 or 15."
  }
}

variable "chargeamps_poll_worker_concurrency" {
  type        = number
  description = "Most logins polled at the same time. This limits the request rate towards Charge Amps; too low and polls are dropped as stale."
  default     = 20

  validation {
    condition     = var.chargeamps_poll_worker_concurrency >= 2 && var.chargeamps_poll_worker_concurrency <= 1000
    error_message = "chargeamps_poll_worker_concurrency must be from 2 to 1000."
  }
}

variable "chargeamps_history_worker_concurrency" {
  type        = number
  description = "Most history months fetched at the same time."
  default     = 2

  validation {
    condition     = var.chargeamps_history_worker_concurrency >= 2 && var.chargeamps_history_worker_concurrency <= 1000
    error_message = "chargeamps_history_worker_concurrency must be from 2 to 1000."
  }
}

#
# Datalake Module (see datalake.tf / datalake_transform.tf / glue.tf). Same enable_<part> + <part>_config
# pattern as terraform-aws-xitapi-ferroamp / terraform-aws-p42_swiss_army_knife.
#

variable "enable_data_lake" {
  type        = bool
  description = "Enable datalake capability on the ChargeAmps table: turns on its DynamoDB stream and wires up a Kinesis Firehose delivery stream (via terraform-aws-p42_ddb's ADD_LAKE mode) that lands Parquet data in var.data_lake_config.bucket_name, cataloged by the Glue table in glue.tf."
  default     = false
}

variable "data_lake_config" {
  type = object({
    bucket_name        = string
    prefix             = optional(string, "raw/chargeamps")
    glue_database_name = optional(string, "pal_analytics")
    compression_format = optional(string, "UNCOMPRESSED")
    buffering_interval = optional(number, 300)
  })
  description = <<-EOT
    Datalake configuration, only used when enable_data_lake is true.
      bucket_name        - S3 bucket the datalake Firehose delivery stream writes Parquet data to. Required when enable_data_lake is true.
      prefix             - S3 key prefix under bucket_name (further partitioned by charge_point_id/year/month, see glue.tf).
      glue_database_name - Glue Data Catalog database the chargeamps Glue table (glue.tf) is created in. Not created by this module — it must already exist (e.g. the shared 'pal_analytics' database).
      compression_format - Compression format for the Firehose delivery stream's input records. UNCOMPRESSED is typical when Parquet conversion happens on the way out.
      buffering_interval - Buffering interval, in seconds, before the Firehose delivery stream flushes to S3.
  EOT
  default = {
    bucket_name = ""
  }
  validation {
    condition     = !var.enable_data_lake || var.data_lake_config.bucket_name != ""
    error_message = "data_lake_config.bucket_name is required when enable_data_lake is true."
  }
}

variable "chargeamps_api_key_mode" {
  type        = string
  description = "Whose Charge Amps API key is used: 'shared' = the login's own key when it has one, else (and when that is refused) the one key in the SSM parameter. 'per_login' = only each login's own key, no fallback. Own keys are given through the management API and stored KMS-encrypted in ChargeAmpsAccounts. Load them before switching to 'per_login'."
  default     = "shared"

  validation {
    condition     = contains(["shared", "per_login"], var.chargeamps_api_key_mode)
    error_message = "chargeamps_api_key_mode must be 'shared' or 'per_login'."
  }
}
