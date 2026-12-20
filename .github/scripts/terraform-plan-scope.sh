#!/bin/bash
set -euo pipefail

environment=$1
scope=$2

case "$scope" in
  all) exit 0 ;;
  production-news)
    if [[ "$environment" != production ]]; then
      echo "production-news must run in production" >&2
      exit 1
    fi
    ;;
  *)
    echo "Unknown Terraform plan scope: $scope" >&2
    exit 1
    ;;
esac

# The recovery must leave pending changes to the production API and database out of this apply.
targets=(
  module.batch2.aws_cloudwatch_event_target.trend_news_event_target
  module.batch2.aws_lambda_permission.trend_news_lambda_permission
  module.batch2.aws_iam_role_policy.batch_lambda_trend_news_policy
  module.resource2.aws_route53_record.additional_domain
)
{
  printf 'TF_CLI_ARGS_plan='
  printf '%s ' "${targets[@]/#/-target=}"
  printf '\n'
} >> "$GITHUB_ENV"
