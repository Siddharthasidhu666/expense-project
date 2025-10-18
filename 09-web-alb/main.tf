resource "aws_lb" "web-alb" {
  name               = "${var.project_name}-${var.environment}-web-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [data.aws_ssm_parameter.web-alb_id.value]
  subnets            = [
    for id in split(",", data.aws_ssm_parameter.public_subnet_ids.value) :
    trimspace(id)
  ]

  enable_deletion_protection = false
   tags = merge(var.common_tags, var.web-alb_tags,

    {
      Name = "${var.project_name}-${var.environment}-web-alb"
    }

  )
}

resource "aws_lb_listener" "fixedresponse" {
  load_balancer_arn = aws_lb.web-alb.arn

  port              = "443"
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-2016-08"
  certificate_arn   = data.aws_ssm_parameter.certificate_arn.value

  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/html"
      message_body = "<h1>This is fixed response from web ALB</h1>"
      status_code  = "200"
    }
  }
}


module "records" {
  source  = "terraform-aws-modules/route53/aws//modules/records"
  version = "~> 3.0"

  zone_name = "sidthu.xyz"

  records = [
    {
      name = "web-${var.environment}"
      type = "A"
      alias = {
        name    = aws_lb.web-alb.dns_name
        zone_id = aws_lb.web-alb.zone_id

      }
    }
  ]

}