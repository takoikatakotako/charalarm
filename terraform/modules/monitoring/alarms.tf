##################################################
# SQS DLQ に1件でも溜まったら通知
##################################################
resource "aws_cloudwatch_metric_alarm" "voip_push_dlq_has_messages" {
  alarm_name          = "${var.name_prefix}-voip-push-dlq-has-messages"
  alarm_description   = "VoIP Push DLQ にメッセージがあります (配信失敗 or デコード失敗)"
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]

  dimensions = {
    QueueName = var.voip_push_dlq_name
  }
}

##################################################
# Worker Lambda のエラー発生
##################################################
resource "aws_cloudwatch_metric_alarm" "worker_errors" {
  alarm_name          = "${var.name_prefix}-worker-errors"
  alarm_description   = "Worker Lambda でエラーが発生しています (VoIP Push 配信失敗)"
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]

  dimensions = {
    FunctionName = var.worker_function_name
  }
}

##################################################
# Batch Lambda が毎分動いていない (ハートビート監視)
##################################################
resource "aws_cloudwatch_metric_alarm" "batch_heartbeat" {
  alarm_name          = "${var.name_prefix}-batch-heartbeat"
  alarm_description   = "Batch Lambda が 10 分以上起動していません (EventBridge 停止 or Lambda 障害)"
  namespace           = "AWS/Lambda"
  metric_name         = "Invocations"
  statistic           = "Sum"
  period              = 600
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]

  dimensions = {
    FunctionName = var.batch_function_name
  }
}

##################################################
# 話題のニュース (batch の trendNews) を作れなかった
##################################################
# batch は JSON でログを出すので、msg で数える。失敗すると Lambda が自動でやり直すため、
# 1 日に数回出ることがある。1 時間に 1 回でも出たら通知する。
# 「解消」の通知は出さない (次の回まで動かないだけで、直ったわけではないため)。
# 失敗が続けば、次の回 (翌日) にまた通知が来る。
locals {
  batch_log_group_name    = "/aws/lambda/${var.batch_function_name}"
  trend_news_metric_space = "Charalarm/${var.name_prefix}"
}

resource "aws_cloudwatch_log_metric_filter" "trend_news_failed" {
  count          = var.trend_news_alarm_enabled ? 1 : 0
  name           = "${var.name_prefix}-trend-news-failed"
  log_group_name = local.batch_log_group_name
  pattern        = "{ $.msg = \"trend news failed\" }"

  metric_transformation {
    name          = "TrendNewsFailures"
    namespace     = local.trend_news_metric_space
    value         = "1"
    default_value = "0"
  }
}

resource "aws_cloudwatch_metric_alarm" "trend_news_failed" {
  count               = var.trend_news_alarm_enabled ? 1 : 0
  alarm_name          = "${var.name_prefix}-trend-news-failed"
  alarm_description   = "話題のニュースを作れませんでした。前のニュースのまま配信されています。batch のログ (/aws/lambda/${var.batch_function_name}) で \"trend news failed\" を確認してください"
  namespace           = local.trend_news_metric_space
  metric_name         = "TrendNewsFailures"
  statistic           = "Sum"
  period              = 3600
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
}

# X API がクレジット切れ (402 Payment Required) を返した
resource "aws_cloudwatch_log_metric_filter" "x_api_payment_required" {
  count          = var.trend_news_alarm_enabled ? 1 : 0
  name           = "${var.name_prefix}-x-api-payment-required"
  log_group_name = local.batch_log_group_name
  pattern        = "{ $.msg = \"trend news search failed\" && $.error = \"*status 402*\" }"

  metric_transformation {
    name          = "XAPIPaymentRequired"
    namespace     = local.trend_news_metric_space
    value         = "1"
    default_value = "0"
  }
}

resource "aws_cloudwatch_metric_alarm" "x_api_payment_required" {
  count               = var.trend_news_alarm_enabled ? 1 : 0
  alarm_name          = "${var.name_prefix}-x-api-payment-required"
  alarm_description   = "X API のクレジットが尽きました (402)。話題のニュースを作れません。console.x.com でクレジットを足してください"
  namespace           = local.trend_news_metric_space
  metric_name         = "XAPIPaymentRequired"
  statistic           = "Sum"
  period              = 3600
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
}
