data "aws_ssm_parameter" "app-alb_id" {
  name = "/${var.project_name}/${var.environment}/app-alb"
}
data "aws_ssm_parameter" "private_subnet_ids" {
  name = "/${var.project_name}/${var.environment}/private_subnet_ids"
}