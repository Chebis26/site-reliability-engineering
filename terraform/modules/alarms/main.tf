locals {
  alarm_prefix = "${var.service_name}-${var.environment}"
}

# Availability SLO alarm (error rate)
resource "aws_cloudwatch_metric_alarm" "availability_slo" {
  alarm_name          = "${local.alarm_prefix}-availability-slo-breach"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = var.availability_evaluation_periods
  threshold           = 100 - (var.availability_slo_percent)
  alarm_description   = "SLO BREACH: ${var.service_name} availability below ${var.availability_slo_percent}%"
  alarm_actions       = var.critical_alarm_actions
  ok_actions          = var.ok_alarm_actions
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "error_rate"
    expression  = "(errors / requests) * 100"
    label       = "Error Rate %"
    return_data = true
  }

  metric_query {
    id = "errors"
    metric {
      metric_name = "5XXError"
      namespace   = "AWS/ApplicationELB"
      period      = 60
      stat        = "Sum"
      dimensions  = { LoadBalancer = var.alb_arn_suffix }
    }
  }

  metric_query {
    id = "requests"
    metric {
      metric_name = "RequestCount"
      namespace   = "AWS/ApplicationELB"
      period      = 60
      stat        = "Sum"
      dimensions  = { LoadBalancer = var.alb_arn_suffix }
    }
  }
}

# Latency p99 SLO alarm
resource "aws_cloudwatch_metric_alarm" "latency_p99_slo" {
  alarm_name          = "${local.alarm_prefix}-latency-p99-slo-breach"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  threshold           = var.latency_p99_ms / 1000.0
  alarm_description   = "SLO BREACH: ${var.service_name} p99 latency exceeds ${var.latency_p99_ms}ms"
  alarm_actions       = var.warning_alarm_actions
  treat_missing_data  = "notBreaching"

  metric_name = "TargetResponseTime"
  namespace   = "AWS/ApplicationELB"
  period      = 60
  extended_statistic = "p99"
  dimensions  = { LoadBalancer = var.alb_arn_suffix }
}

# Error budget burn rate alarms (fast burn = page immediately)
resource "aws_cloudwatch_metric_alarm" "fast_burn" {
  alarm_name          = "${local.alarm_prefix}-error-budget-fast-burn"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  threshold           = var.fast_burn_threshold
  alarm_description   = "ERROR BUDGET FAST BURN: ${var.service_name} burning error budget at 14x rate — will exhaust in 1 hour"
  alarm_actions       = var.critical_alarm_actions
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "burn_rate"
    expression  = "(errors / requests) / (1 - ${var.availability_slo_percent / 100})"
    return_data = true
  }

  metric_query {
    id = "errors"
    metric {
      metric_name = "5XXError"
      namespace   = "AWS/ApplicationELB"
      period      = 300
      stat        = "Sum"
      dimensions  = { LoadBalancer = var.alb_arn_suffix }
    }
  }

  metric_query {
    id = "requests"
    metric {
      metric_name = "RequestCount"
      namespace   = "AWS/ApplicationELB"
      period      = 300
      stat        = "Sum"
      dimensions  = { LoadBalancer = var.alb_arn_suffix }
    }
  }
}

# Composite alarm for SEV-1 declaration
resource "aws_cloudwatch_composite_alarm" "sev1" {
  alarm_name        = "${local.alarm_prefix}-SEV1"
  alarm_description = "SEV-1: Multiple SLO signals indicate service outage"
  alarm_rule        = "ALARM(${aws_cloudwatch_metric_alarm.availability_slo.alarm_name}) AND ALARM(${aws_cloudwatch_metric_alarm.fast_burn.alarm_name})"
  alarm_actions     = var.critical_alarm_actions
}

# CloudWatch dashboard
resource "aws_cloudwatch_dashboard" "slo" {
  dashboard_name = "${local.alarm_prefix}-slo"

  dashboard_body = jsonencode({
    widgets = [
      {
        type       = "metric"
        properties = {
          title  = "Availability (SLO: ${var.availability_slo_percent}%)"
          period = 300
          stat   = "Average"
          metrics = [["AWS/ApplicationELB", "RequestCount", "LoadBalancer", var.alb_arn_suffix]]
        }
      },
      {
        type       = "alarm"
        properties = {
          title  = "SLO Alarms"
          alarms = [
            aws_cloudwatch_metric_alarm.availability_slo.arn,
            aws_cloudwatch_metric_alarm.latency_p99_slo.arn,
            aws_cloudwatch_metric_alarm.fast_burn.arn,
          ]
        }
      }
    ]
  })
}

output "sev1_alarm_arn" { value = aws_cloudwatch_composite_alarm.sev1.arn }
