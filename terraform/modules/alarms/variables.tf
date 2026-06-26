variable "service_name" { type = string }
variable "environment" { type = string }
variable "alb_arn_suffix" { type = string }
variable "availability_slo_percent" { type = number; default = 99.9 }
variable "latency_p99_ms" { type = number; default = 500 }
variable "fast_burn_threshold" { type = number; default = 14 }
variable "availability_evaluation_periods" { type = number; default = 5 }
variable "critical_alarm_actions" { type = list(string); default = [] }
variable "warning_alarm_actions" { type = list(string); default = [] }
variable "ok_alarm_actions" { type = list(string); default = [] }
