locals {
  has_news_function        = var.trend_news_image_tag != "" && var.x_bearer_token_ssm_parameter_name != ""
  trend_news_function_name = local.has_news_function ? aws_lambda_function.trend_news[0].function_name : aws_lambda_function.batch_lambda_function.function_name
  trend_news_function_arn  = local.has_news_function ? aws_lambda_function.trend_news[0].arn : aws_lambda_function.batch_lambda_function.arn
  trend_news_input         = jsonencode({ job = "trendNews" })
  trend_news_environment = {
    CHARALARM_X_BEARER_TOKEN        = var.x_bearer_token_ssm_parameter_name == "" ? "" : "ssm://${var.x_bearer_token_ssm_parameter_name}"
    CHARALARM_RESOURCE_BUCKET_NAME  = var.resource_bucket_name
    CHARALARM_GCP_PROJECT           = var.gcp_project
    CHARALARM_GCP_CREDENTIAL_CONFIG = var.gcp_credential_config
    CHARALARM_LLM_MODEL             = var.llm_model
  }
}

resource "aws_cloudwatch_log_group" "trend_news" {
  count             = local.has_news_function ? 1 : 0
  name              = "/aws/lambda/charalarm-trend-news"
  retention_in_days = 30
}

resource "aws_lambda_function" "trend_news" {
  count         = local.has_news_function ? 1 : 0
  function_name = "charalarm-trend-news"
  package_type  = "Image"
  image_uri     = "${var.batch_function_image_uri}:${var.trend_news_image_tag}"
  architectures = ["arm64"]
  timeout       = 300
  # Vertex AI の本番 Workload Identity は batch-lambda-role2 を許可している。
  role = aws_iam_role.batch_lambda_role.arn

  environment {
    variables = local.trend_news_environment
  }

  depends_on = [
    aws_cloudwatch_log_group.trend_news,
    aws_iam_role_policy.batch_lambda_trend_news_policy,
    aws_iam_role_policy_attachment.batch_lambda_role_basic_execution_policy_attachment,
  ]
}

# 初回の Apply で、次回の定期実行を待たずに配信を開始する。
resource "aws_lambda_invocation" "initial_trend_news" {
  count         = local.has_news_function ? 1 : 0
  function_name = aws_lambda_function.trend_news[0].function_name
  input         = local.trend_news_input
}
