# API Lambda Function
resource "aws_lambda_function" "api_lambda_function" {
  function_name = "charalarm-api"
  timeout       = 30
  role          = aws_iam_role.api_lambda_function_role.arn
  image_uri     = "${var.api_lambda_function_image_uri}:${var.api_lambda_function_image_tag}"
  package_type  = "Image"
  architectures = ["arm64"]

  environment {
    variables = {
      "CHARALARM_AWS_PROFILE"       = "",
      "CHARALARM_RESOURCE_BASE_URL" = var.resource_base_url,
      # 秘密値は焼き込まず "ssm://<param名>" ポインタを渡し、起動時にアプリが SSM から解決する
      "OPENAI_API_KEY"         = var.openai_api_key_ssm_parameter_name == "" ? "" : "ssm://${var.openai_api_key_ssm_parameter_name}",
      "CHARALARM_LLM_PROVIDER" = var.llm_provider,
      "CHARALARM_LLM_MODEL"    = var.llm_model,
      # Vertex AI へは Workload Identity 連携で認証する (SA の鍵は使わない)
      "CHARALARM_GCP_PROJECT"           = var.gcp_project,
      "CHARALARM_GCP_CREDENTIAL_CONFIG" = var.gcp_credential_config,
      "CHARALARM_TTS_MODEL"             = var.tts_model,
      "CHARALARM_TTS_VOICE"             = var.tts_voice
      # ElevenLabs の声のキャラ (chara-table の elevenLabsVoice) に使う。空なら Gemini の声で話す
      "CHARALARM_ELEVENLABS_API_KEY" = var.elevenlabs_api_key_ssm_parameter_name == "" ? "" : "ssm://${var.elevenlabs_api_key_ssm_parameter_name}"
      "CHARALARM_ELEVENLABS_MODEL"   = var.elevenlabs_model
      # true ならキャラの声 (/tts) はプレミアムの人だけ。無料の人はアプリが iPhone の読み上げで話す
      "CHARALARM_TTS_PREMIUM_ONLY" = var.tts_premium_only ? "true" : "false"
      # 問い合わせ・返事の報告を届ける Slack。トークンのパラメータ名かチャンネルが空なら /contact は受けない
      "CHARALARM_SLACK_BOT_TOKEN"          = var.slack_bot_token_ssm_parameter_name == "" ? "" : "ssm://${var.slack_bot_token_ssm_parameter_name}"
      "CHARALARM_SLACK_CONTACT_CHANNEL_ID" = var.slack_contact_channel_id
      "CHARALARM_SLACK_CONTACT_LABEL"      = var.slack_contact_label
      # アプリの「広告を見た」でおしゃべりを増やすか (development だけ。ほかは AdMob の知らせ (SSV) で増やす)
      "CHARALARM_AD_REWARD_FROM_APP" = var.ad_reward_from_app ? "true" : "false"
      # RevenueCat の Webhook の Authorization ヘッダ。パラメータ名が空なら Webhook は受けない
      "CHARALARM_REVENUECAT_WEBHOOK_AUTHORIZATION" = var.revenuecat_webhook_authorization_ssm_parameter_name == "" ? "" : "ssm://${var.revenuecat_webhook_authorization_ssm_parameter_name}"
      # 天気 (WeatherKit REST API)。鍵のパラメータ名が空なら天気は使わない
      "CHARALARM_WEATHERKIT_TEAM_ID"     = var.weatherkit_team_id,
      "CHARALARM_WEATHERKIT_SERVICE_ID"  = var.weatherkit_service_id,
      "CHARALARM_WEATHERKIT_KEY_ID"      = var.weatherkit_key_id,
      "CHARALARM_WEATHERKIT_PRIVATE_KEY" = var.weatherkit_private_key_ssm_parameter_name == "" ? "" : "ssm://${var.weatherkit_private_key_ssm_parameter_name}"
      # Firebase App Check。プロジェクト番号が空なら確かめない
      "CHARALARM_APP_CHECK_PROJECT_NUMBER" = var.app_check_project_number,
      "CHARALARM_APP_CHECK_MODE"           = var.app_check_mode
    }
  }

  # image_uri は GitHub Actions でデプロイするため Terraform の管理外とする
  lifecycle {
    ignore_changes = [image_uri]
  }
}

resource "aws_lambda_function_url" "api_lambda_function_url" {
  function_name      = aws_lambda_function.api_lambda_function.function_name
  authorization_type = "NONE"
}

resource "aws_lambda_permission" "api_lambda_permission" {
  statement_id           = "AllowCloudFrontServicePrincipal"
  function_url_auth_type = "NONE"
  action                 = "lambda:InvokeFunctionUrl"
  function_name          = aws_lambda_function.api_lambda_function.function_name
  principal              = "cloudfront.amazonaws.com"
}

# CloudFront Distribution
resource "aws_cloudfront_distribution" "api_cloudfront_distribution" {
  enabled         = true
  is_ipv6_enabled = true

  aliases = [
    "${var.api_record_name}.${var.root_domain_name}",
  ]

  origin {
    domain_name = "${aws_lambda_function_url.api_lambda_function_url.url_id}.lambda-url.ap-northeast-1.on.aws"
    origin_id   = "${aws_lambda_function_url.api_lambda_function_url.url_id}.lambda-url.ap-northeast-1.on.aws"

    custom_origin_config {
      http_port                = 80
      https_port               = 443
      origin_keepalive_timeout = 5
      origin_protocol_policy   = "https-only"
      origin_read_timeout      = 30
      origin_ssl_protocols = [
        "TLSv1.2",
      ]
    }
  }

  default_cache_behavior {
    cache_policy_id          = local.cache_policy_id
    compress                 = true
    allowed_methods          = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods           = ["GET", "HEAD"]
    target_origin_id         = "${aws_lambda_function_url.api_lambda_function_url.url_id}.lambda-url.ap-northeast-1.on.aws"
    origin_request_policy_id = local.origin_request_policy_id

    viewer_protocol_policy = "redirect-to-https"
    min_ttl                = 0
    default_ttl            = 0
    max_ttl                = 0
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
      locations        = []
    }
  }

  viewer_certificate {
    acm_certificate_arn            = var.api_cloudfront_certificate
    cloudfront_default_certificate = false
    minimum_protocol_version       = "TLSv1.2_2021"
    ssl_support_method             = "sni-only"
  }
}

# Record
resource "aws_route53_record" "api_record" {
  zone_id = var.root_domain_zone_id
  name    = var.api_record_name
  type    = "A"

  alias {
    evaluate_target_health = false
    name                   = aws_cloudfront_distribution.api_cloudfront_distribution.domain_name
    zone_id                = local.cloudfront_zone_id
  }
}

##################################################
# Log Group
##################################################
# Lambda が自動で作ったロググループを Terraform で持ち、保持期間を付ける (#278)。
# 既存のロググループは environment の import ブロックで取り込む。
resource "aws_cloudwatch_log_group" "api_log_group" {
  name              = "/aws/lambda/${aws_lambda_function.api_lambda_function.function_name}"
  retention_in_days = 30
}
