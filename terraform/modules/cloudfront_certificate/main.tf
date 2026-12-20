terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0"
    }
  }
}

# ACM Certificate
resource "aws_acm_certificate" "acm_certificate" {
  domain_name               = var.domain_name
  validation_method         = "DNS"
  key_algorithm             = "RSA_2048"
  subject_alternative_names = var.subject_alternative_names

  # CloudFront が新しい証明書へ切り替わるまで、使用中の証明書を残す。
  lifecycle {
    create_before_destroy = true
  }
}


locals {
  validation_options = {
    for option in aws_acm_certificate.acm_certificate.domain_validation_options :
    option.domain_name => option
  }
}

resource "aws_route53_record" "certificate_validation_record" {
  for_each = toset(concat([var.domain_name], var.subject_alternative_names))

  zone_id = var.zone_id
  name    = local.validation_options[each.key].resource_record_name
  type    = local.validation_options[each.key].resource_record_type
  ttl     = 300
  records = [local.validation_options[each.key].resource_record_value]
}

resource "aws_acm_certificate_validation" "acm_certificate_validation" {
  certificate_arn         = aws_acm_certificate.acm_certificate.arn
  validation_record_fqdns = [for record in aws_route53_record.certificate_validation_record : record.fqdn]
}
