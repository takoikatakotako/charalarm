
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
  domain_name = local.resource_domain2
}

# 旧 URL と現行 URL を同じ CloudFront 配信で受ける。現行証明書とその DNS 検証は新しい証明書の発行まで引き継ぐ。
resource "aws_acm_certificate" "resource_compatibility" {
  provider                  = aws.virginia
  domain_name               = local.legacy_resource_domain
  subject_alternative_names = [local.resource_domain2]
  validation_method         = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

locals {
  resource_validation_options = {
    for option in aws_acm_certificate.resource_compatibility.domain_validation_options :
    option.domain_name => option
  }
}

resource "aws_route53_record" "legacy_resource_validation" {
  zone_id = module.root_domain.zone_id
  name    = local.resource_validation_options[local.legacy_resource_domain].resource_record_name
  type    = local.resource_validation_options[local.legacy_resource_domain].resource_record_type
  ttl     = 300
  records = [local.resource_validation_options[local.legacy_resource_domain].resource_record_value]
}

resource "aws_acm_certificate_validation" "resource_compatibility" {
  provider        = aws.virginia
  certificate_arn = aws_acm_certificate.resource_compatibility.arn
  # 現行ドメインの ACM 検証 CNAME は既存モジュールで管理する。
  validation_record_fqdns = [
    aws_route53_record.legacy_resource_validation.fqdn,
    local.resource_validation_options[local.resource_domain2].resource_record_name,
  ]
  depends_on = [module.cloudfront_resource_certificate]
}

module "resource2" {
  source              = "../../modules/resource"
  bucket_name         = local.resource_bucket_name2
  acm_certificate_arn = aws_acm_certificate_validation.resource_compatibility.certificate_arn
  domain              = local.resource_domain2
  additional_domains  = [local.legacy_resource_domain]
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
  domain_name = "${local.api_record_name2}.${local.root_domain}"
}

module "api" {
  source                        = "../../modules/api"
  api_lambda_function_image_uri = "448049807848.dkr.ecr.ap-northeast-1.amazonaws.com/charalarm-api"
  api_lambda_function_image_tag = "992849240ea04acbecc2d8f4f682017b6eb0418b"
  root_domain_name              = local.root_domain
  api_record_name               = local.api_record_name2
  api_cloudfront_certificate    = module.cloudfront_api_certificate.certificate_arn
  root_domain_zone_id           = module.root_domain.zone_id
  resource_base_url             = "https://${local.resource_domain2}"

  # 会話は Vertex AI の Gemini（OpenAI は使わない）。認証は Workload Identity 連携 (#280)
  llm_provider = "gemini"
  llm_model    = "gemini-3.1-flash-lite"

  # 会話・TTS は shared の Vertex AI を使う (gcp-iac の terraform/shared/charalarm.tf)
  gcp_project           = "takoikatakotako-shared"
  gcp_credential_config = local.gcp_credential_config

  # 天気 (WeatherKit REST API)。鍵は development・staging と同じ「Charalarm WeatherKit」の .p8 を
  # SecureString で Parameter Store に手で置く。**SSM に置いてから Apply する**（無いと API が起動時に止まる）
  weatherkit_team_id                        = "5RH346BQ66"
  weatherkit_service_id                     = "com.swiswiswift.charalarm.weatherkit"
  weatherkit_key_id                         = "F965S53HW8"
  weatherkit_private_key_ssm_parameter_name = "/charalarm/production/weatherkit-private-key"

  # Firebase App Check (characteralarm-prd)。/chat・/tts・/weather で正しいトークンの無いリクエストを 401 で弾く (#261)。
  # この Apply で Vertex AI (費用のかかる API) を使い始めるので、最初から enforce にする。
  # 4.x のアプリは /chat・/tts・/weather を呼ばない (/user/signup は enforce でも記録だけ)。
  # **リリース前に**、Firebase の characteralarm-prd で iOS アプリの App Attest を登録し、TestFlight で 401 にならないことを確かめる
  app_check_project_number = "951021888899"
  app_check_mode           = "enforce"

  # RevenueCat の Webhook の Authorization ヘッダの値 (RevenueCat 側と同じ文字列)
  revenuecat_webhook_authorization_ssm_parameter_name = "/charalarm/production/revenuecat-webhook-authorization"

  # 問い合わせ・返事の報告を届ける Slack (アプリ charalarm-contact、プライベートチャンネル #contact-charalarm)。
  # ユーザーのメールアドレスなどが届くので、development・staging とはチャンネルを分ける。
  # トークンは development と同じ。**SSM に置いてから Apply する**（無いと API が起動時に止まる）
  slack_bot_token_ssm_parameter_name = "/charalarm/production/slack-bot-token"
  slack_contact_channel_id           = "C0CPHUGV141"
}


##############################################################
# Batch
##############################################################
module "batch2" {
  source                   = "../../modules/batch2"
  batch_function_image_uri = "448049807848.dkr.ecr.ap-northeast-1.amazonaws.com/charalarm-batch"
  batch_function_image_tag = "ffe24e8fbfea805d4f0b64d28765a909edb7654c"
  resource_base_url        = "https://${local.resource_domain2}"

  # 1 日 1 回、日本時間 4 時。アラームと異なる Lambda で既存の本番用 X トークンを使う。
  # development にデプロイ済みの #405 のイメージにニュース生成が含まれる。
  trend_news_image_tag              = "ec8c9475a6435a14ce99549f63db3bec7b849143"
  x_bearer_token_ssm_parameter_name = "/charalarm/production/x-api-bearer-token"
  trend_news_schedule_expression    = "cron(0 19 * * ? *)"
  resource_bucket_name              = local.resource_bucket_name2
  gcp_project                       = "takoikatakotako-shared"
  gcp_credential_config             = local.gcp_credential_config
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
  apns_ssm_parameter_prefix   = "/charalarm/production/apns"
}


##############################################################
# Database
##############################################################
module "dynamodb" {
  source = "../../modules/dynamodb"
}


##############################################################
# LP
##############################################################
module "lp" {
  source              = "../../modules/lp"
  bucket_name         = local.lp_bucket_name
  acm_certificate_arn = local.lp_acm_certificate_arn
  domain              = local.lp_domain
  zone_id             = local.route53_zone_id
}


##############################################################
# Vertex AI (Gemini) の credential config
##############################################################
# API Lambda の実行ロールの AWS 認証情報を、Workload Identity 連携で
# GCP の charalarm-tts SA (shared) のトークンに交換する。秘密値は含まない。
# プロジェクト番号 1093415191558 は takoikatakotako-shared。プロバイダ production は gcp-iac #64 で作る
locals {
  gcp_credential_config = jsonencode({
    type                              = "external_account"
    audience                          = "//iam.googleapis.com/projects/1093415191558/locations/global/workloadIdentityPools/charalarm-aws/providers/production"
    subject_token_type                = "urn:ietf:params:aws:token-type:aws4_request"
    token_url                         = "https://sts.googleapis.com/v1/token"
    service_account_impersonation_url = "https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/charalarm-tts@takoikatakotako-shared.iam.gserviceaccount.com:generateAccessToken"
    credential_source = {
      environment_id                 = "aws1"
      regional_cred_verification_url = "https://sts.{region}.amazonaws.com?Action=GetCallerIdentity&Version=2011-06-15"
    }
  })
}
