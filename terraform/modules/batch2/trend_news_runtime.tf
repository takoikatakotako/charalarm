resource "aws_cloudwatch_log_group" "trend_news" {
  count             = var.dedicated_trend_news == null ? 0 : 1
  name              = "/aws/lambda/charalarm-trend-news"
  retention_in_days = 30
}

resource "aws_lambda_function" "trend_news" {
  count         = var.dedicated_trend_news == null ? 0 : 1
  function_name = "charalarm-trend-news"
  package_type  = "Image"
  image_uri     = "${var.batch_function_image_uri}:${var.dedicated_trend_news.image_tag}"
  architectures = ["arm64"]
  timeout       = 300
  # Vertex AI の本番 Workload Identity は batch-lambda-role2 を許可している。
  role = aws_iam_role.batch_lambda_role.arn

  environment {
    variables = {
      CHARALARM_X_BEARER_TOKEN        = "ssm://${var.dedicated_trend_news.token_parameter}"
      CHARALARM_RESOURCE_BUCKET_NAME  = var.dedicated_trend_news.bucket_name
      CHARALARM_GCP_PROJECT           = var.dedicated_trend_news.gcp_project
      CHARALARM_GCP_CREDENTIAL_CONFIG = var.dedicated_trend_news.gcp_credentials
      CHARALARM_LLM_MODEL             = var.llm_model
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.trend_news,
    aws_iam_role_policy.batch_lambda_trend_news_policy,
    aws_iam_role_policy_attachment.batch_lambda_role_basic_execution_policy_attachment,
  ]
}

resource "aws_cloudwatch_event_rule" "dedicated_trend_news" {
  count               = var.dedicated_trend_news == null ? 0 : 1
  name                = "charalarm-trend-news"
  description         = "Generate and publish trend news"
  schedule_expression = var.dedicated_trend_news.schedule
}

resource "aws_cloudwatch_event_target" "dedicated_trend_news" {
  count     = var.dedicated_trend_news == null ? 0 : 1
  target_id = "trend-news"
  rule      = aws_cloudwatch_event_rule.dedicated_trend_news[0].name
  arn       = aws_lambda_function.trend_news[0].arn
  input     = jsonencode({ job = "trendNews" })
}

resource "aws_lambda_permission" "dedicated_trend_news" {
  count         = var.dedicated_trend_news == null ? 0 : 1
  statement_id  = "AllowTrendNewsFromCloudWatch"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.trend_news[0].function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.dedicated_trend_news[0].arn
}
