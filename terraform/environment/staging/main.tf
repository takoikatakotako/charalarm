
##############################################################
# Common
##############################################################
module "root_domain" {
  source = "../../modules/domain"
  name   = local.root_domain2
}


##############################################################
# Resource
##############################################################
module "cloudfront_resource_certificate" {
  source = "../../modules/cloudfront_certificate"
  providers = {
    aws = aws.virginia
  }
  zone_id     = module.root_domain.zone_id
  domain_name = local.resource_domain2
}

module "resource2" {
  source              = "../../modules/resource"
  bucket_name         = local.resource_bucket_name2
  acm_certificate_arn = module.cloudfront_resource_certificate.certificate_arn
  domain              = local.resource_domain2
  zone_id             = module.root_domain.zone_id
}


##############################################################
# API
##############################################################
module "cloudfront_api_certificate" {
  source = "../../modules/cloudfront_certificate"
  providers = {
    aws = aws.virginia
  }
  zone_id     = module.root_domain.zone_id
  domain_name = "${local.api_record_name2}.${local.root_domain2}"
}

module "api" {
  source                        = "../../modules/api"
  api_lambda_function_image_uri = "448049807848.dkr.ecr.ap-northeast-1.amazonaws.com/charalarm-api"
  api_lambda_function_image_tag = "992849240ea04acbecc2d8f4f682017b6eb0418b"
  root_domain_name              = local.root_domain2
  api_record_name               = local.api_record_name2
  api_cloudfront_certificate    = module.cloudfront_api_certificate.certificate_arn
  root_domain_zone_id           = module.root_domain.zone_id
  resource_base_url             = "https://${local.resource_domain2}"

  openai_api_key_ssm_parameter_name = "/charalarm/staging/openai-api-key"

  # RevenueCat の Webhook の Authorization ヘッダの値 (RevenueCat 側と同じ文字列)
  revenuecat_webhook_authorization_ssm_parameter_name = "/charalarm/staging/revenuecat-webhook-authorization"
}


##############################################################
# Batch
##############################################################
module "batch2" {
  source                   = "../../modules/batch2"
  batch_function_image_uri = "448049807848.dkr.ecr.ap-northeast-1.amazonaws.com/charalarm-batch"
  batch_function_image_tag = "ffe24e8fbfea805d4f0b64d28765a909edb7654c"
  resource_base_url        = "https://${local.resource_domain2}"
}



##############################################################
# Worker
##############################################################
module "worker2" {
  source                    = "../../modules/worker2"
  worker_function_image_uri = "448049807848.dkr.ecr.ap-northeast-1.amazonaws.com/charalarm-worker"
  worker_function_image_tag = "251a4fadeba1a2543514fd766945cf4ef03ced7d"
  resource_base_url         = "https://${local.resource_domain2}"
}

module "sqs" {
  source                     = "../../modules/sqs"
  worker_lambda_function_arn = module.worker2.worker_lambda_function_arn
}

module "platform_application" {
  source                      = "../../modules/platform_application"
  apple_platform_team_id      = "5RH346BQ66"
  apple_platform_bundle_id    = "com.charalarm.staging"
  ios_push_platform_principal = "NL6K5FR5S8"
  apns_ssm_parameter_prefix   = "/charalarm/staging/apns"
}


##############################################################
# Database
##############################################################
module "dynamodb" {
  source = "../../modules/dynamodb"
}
