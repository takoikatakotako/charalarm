data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id

  cloudfront_zone_id = "Z2FDTNDATAQYW2"

  # CachingDisabled (Managed Policy)
  cache_policy_id = "4135ea2d-6df8-44a3-9df3-4b5a84be39ad"

  # AllViewerExceptHostHeader (Managed Policy)
  origin_request_policy_id = "b689b0a8-53d0-40ab-baf2-68738e2966ac"
}

variable "api_lambda_function_image_uri" {
  type = string
}

variable "api_lambda_function_image_tag" {
  type = string
}

variable "root_domain_name" {
  type = string
}

variable "api_record_name" {
  type = string
}

variable "root_domain_zone_id" {
  type = string
}

variable "api_cloudfront_certificate" {
  type = string
}

variable "resource_base_url" {
  type = string
}

# 会話用 LLM を OpenAI にするときの API キーを保持する SSM パラメータ名。
# 秘密値は SSM Parameter Store (SecureString) に手動投入し、名前だけを渡す。
# 会話を Gemini にした環境では空にする（OpenAI のキーを読まない）。
variable "openai_api_key_ssm_parameter_name" {
  type    = string
  default = ""
}

# RevenueCat の Webhook に設定する Authorization ヘッダの値を保持する SSM パラメータ名。
# 秘密値は SSM Parameter Store (SecureString) に手動投入し、名前だけを渡す。空なら Webhook は受けない。
# 問い合わせ・返事の報告 (/contact) を届ける Slack の Bot トークン (xoxb-) を保持する SSM パラメータ名。
# 秘密の値なので SSM Parameter Store (SecureString) に手で置き、名前だけを渡す。空なら /contact は 503。
variable "slack_bot_token_ssm_parameter_name" {
  type    = string
  default = ""
}

# 問い合わせ・返事の報告を届ける Slack のチャンネル ID (C から始まる。秘密ではない)
variable "slack_contact_channel_id" {
  type    = string
  default = ""
}

# アプリの「広告を見た」をそのまま信じて、おしゃべりを増やすか。テスト広告では AdMob の知らせ (SSV) が届かないので development だけ true
variable "ad_reward_from_app" {
  type    = bool
  default = false
}

# Slack のメッセージの頭に付ける環境の名前 (dev・stg)。チャンネルを共有する環境を見分ける。本番は空
variable "slack_contact_label" {
  type    = string
  default = ""
}

variable "revenuecat_webhook_authorization_ssm_parameter_name" {
  type    = string
  default = ""
}

variable "llm_provider" {
  type    = string
  default = "openai"
}

variable "llm_model" {
  type    = string
  default = "gpt-4o-mini"
}

# 音声合成 (Vertex AI の Gemini TTS)。gcp_project が空なら /tts は 503 を返す。
variable "gcp_project" {
  type    = string
  default = ""
}

# Workload Identity 連携の credential config (external_account の JSON)。秘密値は含まない。
variable "gcp_credential_config" {
  type    = string
  default = ""
}

variable "tts_model" {
  type    = string
  default = "gemini-3.8-flash-tts"
}

variable "tts_voice" {
  type    = string
  default = "ja-jp-advisor-5"
}

# 天気 (WeatherKit REST API)。Apple Developer で作った鍵・Service ID を渡す。
# 鍵 (.p8) は SecureString で Parameter Store に手で置き、そのパラメータ名を渡す。空なら天気は使わない
variable "weatherkit_team_id" {
  type    = string
  default = ""
}

variable "weatherkit_service_id" {
  type    = string
  default = ""
}

variable "weatherkit_key_id" {
  type    = string
  default = ""
}

variable "weatherkit_private_key_ssm_parameter_name" {
  type    = string
  default = ""
}

# Firebase App Check (本物のアプリからのリクエストか)。
# project_number は Firebase のプロジェクト番号 (GoogleService-Info.plist の GCM_SENDER_ID)。空なら確かめない
variable "app_check_project_number" {
  type    = string
  default = ""
}

# off / monitor (記録だけ) / enforce (/chat・/tts・/weather で弾く。/user/signup は 4.x のため記録だけ)
variable "app_check_mode" {
  type    = string
  default = "off"

  validation {
    condition     = contains(["off", "monitor", "enforce"], var.app_check_mode)
    error_message = "app_check_mode は off / monitor / enforce のどれか"
  }
}

# ElevenLabs の API キーを置いた SecureString の名前。空なら ElevenLabs は使わない
variable "elevenlabs_api_key_ssm_parameter_name" {
  type    = string
  default = ""
}

# ElevenLabs のモデル (日本語の読みが正確で安い eleven_v4_turbo)
variable "elevenlabs_model" {
  type    = string
  default = "eleven_v4_turbo"
}

variable "tts_premium_only" {
  description = "キャラの声 (/tts) をプレミアムの人だけに作るか。無料の人はアプリが iPhone の読み上げで話す"
  type        = bool
  default     = false
}
