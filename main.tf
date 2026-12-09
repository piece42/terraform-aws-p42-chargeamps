module "chargeamps_api" {
  source = "github.com/piece42/terraform-aws-p42_apigateway.git?ref=v1.4.1"
  # source = "../terraform-aws-p42_apigateway"

  # controlpanel_bucket_name = var.controlpanel_bucket_name
  name                  = local.api_name
  description           = "API:s for the Charge Amps puzzle piece /chargeamps/{stage}"
  openapi_spec_filepath = "${path.module}/openapi/chargeamps.yaml"
  swagger_bucket_name   = var.swagger_bucket_name
  adapter_path_name     = "chargeamps"

  template_vars = {
    region     = "eu-west-1"
    api_url    = "https://api.${local.domain_name}/chargeamps/v1/"
    authorizer = var.authorizer
    issuer     = var.issuer
    audience   = var.audience
    api_name   = local.api_name
  }

  # operationId -> Lambda. Management routes go to ChargeAmpsMgmt, read routes to ChargeAmpsApi (see
  # openapi/chargeamps.yaml).
  template_lambda_vars = {
    getManagementConfig_lambda_arn         = "ChargeAmpsMgmt"
    listAccounts_lambda_arn                = "ChargeAmpsMgmt"
    getAccount_lambda_arn                  = "ChargeAmpsMgmt"
    putAccountSettings_lambda_arn          = "ChargeAmpsMgmt"
    deleteAccount_lambda_arn               = "ChargeAmpsMgmt"
    refreshLocationChargePoints_lambda_arn = "ChargeAmpsMgmt"
    putLocationCredentials_lambda_arn      = "ChargeAmpsMgmt"
    putLocationTokens_lambda_arn           = "ChargeAmpsMgmt"
    patchChargePointSessions_lambda_arn    = "ChargeAmpsMgmt"
    listLocationChargePoints_lambda_arn    = "ChargeAmpsMgmt"
    listRfids_lambda_arn                   = "ChargeAmpsMgmt"
    getRfid_lambda_arn                     = "ChargeAmpsMgmt"
    createRfid_lambda_arn                  = "ChargeAmpsMgmt"
    revokeRfid_lambda_arn                  = "ChargeAmpsMgmt"
    putLocationApiKey_lambda_arn           = "ChargeAmpsMgmt"
    getLocationChargePoints_lambda_arn     = "ChargeAmpsApi"
    getChargePointStatus_lambda_arn        = "ChargeAmpsApi"
    getChargePointSessions_lambda_arn      = "ChargeAmpsApi"
    getChargePointMetrics_lambda_arn       = "ChargeAmpsApi"
    getChargePointStatusChanges_lambda_arn = "ChargeAmpsApi"
  }

  stages          = ["v1"]
  domain_name     = ""
  domain_id       = var.domain_id
  certificate_arn = var.certificate_arn
}
