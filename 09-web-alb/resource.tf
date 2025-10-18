resource "aws_ssm_parameter" "web_aws_lb_listener_arn" {
  name  = "/${var.project_name}/${var.environment}/web_aws_lb_listener_arn"
  type  = "String"
  value = aws_lb_listener.fixedresponse.arn
}