

##############################################################
# Common
##############################################################
module "root_domain" {
  source = "../../modules/domain"
  name   = local.root_domain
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
  domain_name = local.resource_domain
}

module "resource" {
  source              = "../../modules/resource"
  bucket_name         = local.resource_bucket_name
  acm_certificate_arn = module.cloudfront_resource_certificate.certificate_arn
  domain              = local.resource_domain
  zone_id             = module.root_domain.zone_id
  # 管理画面から署名付き URL でアップロードする
  cors_allowed_origins = ["https://admin.${local.root_domain}"]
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
  domain_name = "${local.api_record_name}.${local.root_domain}"
}

module "api" {
  source                        = "../../modules/api"
  api_lambda_function_image_uri = "448049807848.dkr.ecr.ap-northeast-1.amazonaws.com/charalarm-api"
  api_lambda_function_image_tag = "992849240ea04acbecc2d8f4f682017b6eb0418b"
  root_domain_name              = local.root_domain
  api_record_name               = local.api_record_name
  api_cloudfront_certificate    = module.cloudfront_api_certificate.certificate_arn
  root_domain_zone_id           = module.root_domain.zone_id
  resource_base_url             = "https://${local.resource_domain}"

  openai_api_key_ssm_parameter_name = "/charalarm/dev/openai-api-key"
  # 5.0.0 の会話は Vertex AI の Gemini で検証する（staging / production は検証後に切り替える）。
  # 認証は TTS と同じ Workload Identity 連携
  llm_provider = "gemini"
  llm_model    = "gemini-3.1-flash-lite"

  # Gemini TTS は sandbox の Vertex AI を使う (gcp-iac の terraform/sandbox/charalarm.tf)
  gcp_project           = "sandbox-492513"
  gcp_credential_config = local.gcp_credential_config

  # 天気 (WeatherKit REST API)。鍵は Apple Developer の「Charalarm WeatherKit」で、
  # .p8 を SecureString で Parameter Store に手で置いてある
  weatherkit_team_id                        = "5RH346BQ66"
  weatherkit_service_id                     = "com.swiswiswift.charalarm.weatherkit"
  weatherkit_key_id                         = "F965S53HW8"
  weatherkit_private_key_ssm_parameter_name = "/charalarm/dev/weatherkit-private-key"

  # Firebase App Check。/chat・/tts・/weather で正しいトークンの無いリクエストを 401 で弾く (#261)。
  # 2026-11〜12 の記録で、実機の development のアプリからの 142 件はすべて ok だった。
  # Simulator はデバッグトークンを Firebase に登録しないと弾かれる (docs/development/api-endpoint.md)
  app_check_project_number = "983259461023"
  app_check_mode           = "enforce"

  # RevenueCat の Webhook の Authorization ヘッダの値 (RevenueCat 側と同じ文字列)
  revenuecat_webhook_authorization_ssm_parameter_name = "/charalarm/dev/revenuecat-webhook-authorization"

  # 問い合わせ・返事の報告を届ける Slack (アプリ charalarm-contact、チャンネル #contact-charalarm-dev-stg は staging と共有)。
  # トークンは **SSM に置いてから Apply する**（無いと API が起動時に止まる）
  slack_bot_token_ssm_parameter_name = "/charalarm/dev/slack-bot-token"

  # 結衣の声 (ElevenLabs)。キーは SecureString で手で置く
  elevenlabs_api_key_ssm_parameter_name = "/charalarm/dev/elevenlabs-api-key"
  slack_contact_channel_id              = "C0CPH8GJ2E5"
  slack_contact_label                   = "dev"

  # テスト広告では AdMob の知らせ (SSV) が届かないので、アプリの「広告を見た」で増やす (#376)
  ad_reward_from_app = true
}


##############################################################
# Batch
##############################################################
module "batch" {
  source                   = "../../modules/batch2"
  batch_function_image_uri = "448049807848.dkr.ecr.ap-northeast-1.amazonaws.com/charalarm-batch"
  batch_function_image_tag = "ffe24e8fbfea805d4f0b64d28765a909edb7654c"
  resource_base_url        = "https://${local.resource_domain}"

  # 話題のニュース。X の Bearer Token は Parameter Store に手で置いてある
  # development は費用を抑えるため、週に 1 回（月曜の日本時間 4 時）だけ動かす。すぐ試すときは手で呼ぶ:
  #   aws lambda invoke --function-name batch-function2 --payload '{"job":"trendNews"}' \
  #     --cli-binary-format raw-in-base64-out /dev/stdout
  x_bearer_token_ssm_parameter_name = "/charalarm/dev/x-api-bearer-token"
  trend_news_schedule_expression    = "cron(0 19 ? * SUN *)"
  trend_news_schedule_enabled       = true
  resource_bucket_name              = local.resource_bucket_name
  gcp_project                       = "sandbox-492513"
  gcp_credential_config             = local.gcp_credential_config
}


##############################################################
# Worker
##############################################################
module "worker" {
  source                    = "../../modules/worker2"
  worker_function_image_uri = "448049807848.dkr.ecr.ap-northeast-1.amazonaws.com/charalarm-worker"
  worker_function_image_tag = "251a4fadeba1a2543514fd766945cf4ef03ced7d"
  resource_base_url         = "https://${local.resource_domain}"
}

module "sqs" {
  source                     = "../../modules/sqs"
  worker_lambda_function_arn = module.worker.worker_lambda_function_arn
}

module "platform_application" {
  source                      = "../../modules/platform_application"
  apple_platform_team_id      = "5RH346BQ66"
  apple_platform_bundle_id    = "com.charalarm.staging"
  ios_push_platform_principal = "NL6K5FR5S8"
  apns_ssm_parameter_prefix   = "/charalarm/dev/apns"
}


##############################################################
# Database
##############################################################
module "dynamodb" {
  source = "../../modules/dynamodb"
}





##############################################################
# Vertex AI (Gemini TTS) の credential config
##############################################################
# API Lambda の実行ロールの AWS 認証情報を、Workload Identity 連携で
# GCP の charalarm-tts SA のトークンに交換する。秘密値は含まない。
locals {
  gcp_credential_config = jsonencode({
    type                              = "external_account"
    audience                          = "//iam.googleapis.com/projects/870183222406/locations/global/workloadIdentityPools/charalarm-aws/providers/development"
    subject_token_type                = "urn:ietf:params:aws:token-type:aws4_request"
    token_url                         = "https://sts.googleapis.com/v1/token"
    service_account_impersonation_url = "https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/charalarm-tts@sandbox-492513.iam.gserviceaccount.com:generateAccessToken"
    credential_source = {
      environment_id                 = "aws1"
      regional_cred_verification_url = "https://sts.{region}.amazonaws.com?Action=GetCallerIdentity&Version=2011-06-15"
    }
  })
}
