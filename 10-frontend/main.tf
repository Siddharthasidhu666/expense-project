module "frontend" {
  source                 = "terraform-aws-modules/ec2-instance/aws"
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = local.public_subnetid
  vpc_security_group_ids = [data.aws_ssm_parameter.frontend.value]
  create_security_group  = false
  metadata_options = {
    http_endpoint               = "enabled"
    http_tokens                 = "optional" # ✅ Allows both IMDSv1 and IMDSv2
    http_put_response_hop_limit = 8
    instance_metadata_tags      = "enabled"
  }
  tags = merge(var.common_tags, var.ec2_tags,

    {
      Name = "${var.project_name}-${var.environment}-frontend"
    }

  )

}

module "records" {
  source  = "terraform-aws-modules/route53/aws//modules/records"
  version = "~> 3.0"

  zone_name = "sidthu.xyz"

  records = [
    {
      name = "frontend-${var.environment}"
      type = "A"
      ttl  = 1
      records = [
        module.frontend.public_ip
      ]
    },
  ]

}

resource "null_resource" "frontend" {
  # Changes to any instance of the cluster requires re-provisioning
  triggers = {
    instance_id = module.frontend.id
  }
  connection {
    type        = "ssh"
    user        = "ec2-user"
    password =    "DevOps321"
    host        = module.frontend.public_ip
  }

  provisioner "file" {

    source      = "bootstarp.sh"  
    destination = "/tmp/bootstarp.sh"
  
    }

  provisioner "remote-exec" {
    # Bootstrap script called with private_ip of each node in the cluster
    inline = [
        "chmod +x /tmp/bootstarp.sh",
        "sudo sh /tmp/bootstarp.sh ${var.Component} ${var.environment}"

    ]
  }
 
}

resource "aws_ec2_instance_state" "frontend" {
  instance_id = module.frontend.id
  state       = "stopped"
  depends_on = [ null_resource.frontend ]
}

resource "aws_ami_from_instance" "frontend" {
  name               = "${var.project_name}-${var.environment}-frontend"
  source_instance_id = module.frontend.id
  depends_on = [ aws_ec2_instance_state.frontend ]
}

resource "null_resource" "frontend_delete" {
    triggers = {
      instance_id = module.frontend.id # this will be triggered everytime instance is created
    }

    connection {
        type     = "ssh"
        user     = "ec2-user"
        password = "DevOps321"
        host     = module.frontend.public_ip
    }

    provisioner "local-exec" {
        command = "aws ec2 terminate-instances --instance-ids ${module.frontend.id} --region us-east-1"
    } 

    depends_on = [ aws_ami_from_instance.frontend ]
}

resource "aws_lb_target_group" "frontend" {
  name     = "${var.project_name}-${var.environment}-frontend-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = data.aws_ssm_parameter.vpc_id.value

  health_check {
    path                = "/"
    port                = 80
    protocol            = "HTTP"
    healthy_threshold   = 2
    unhealthy_threshold = 2
    matcher             = "200-299"
  }
}

resource "aws_launch_template" "frontend" {
  name = "${var.project_name}-${var.environment}-frontend"

  image_id = aws_ami_from_instance.frontend.id
  instance_initiated_shutdown_behavior = "terminate"
  update_default_version = true

  instance_type = "t2.micro"

  metadata_options  {
    http_endpoint               = "enabled"
    http_tokens                 = "optional" # ✅ Allows both IMDSv1 and IMDSv2
    http_put_response_hop_limit = 8
    instance_metadata_tags      = "enabled"
  }


  vpc_security_group_ids = [data.aws_ssm_parameter.frontend.value]

  tag_specifications {
    resource_type = "instance"

    tags = {
      Name = "${var.project_name}-${var.environment}-frontend"
    }
  }
}

resource "aws_autoscaling_group" "frontend" {
  name                      = "${var.project_name}-${var.environment}-frontend"
  max_size                  = 5
  min_size                  = 1
  health_check_grace_period = 60
  health_check_type         = "ELB"
  desired_capacity          = 1
  vpc_zone_identifier       = split(",", data.aws_ssm_parameter.public_subnet_ids.value)
  target_group_arns = [aws_lb_target_group.frontend.arn]
  launch_template {
    id      = aws_launch_template.frontend.id
    version = "$Latest"
  }

  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
    }
    triggers = ["launch_template"]
  }

  tag {
    key                 = "Name"
    value               = "${var.project_name}-${var.environment}-frontend"
    propagate_at_launch = true
  }

  timeouts {
    delete = "15m"
  }

}



resource "aws_autoscaling_policy" "frontend" {

  name                   = "${var.project_name}-${var.environment}-frontend"
  autoscaling_group_name = aws_autoscaling_group.frontend.name
  policy_type            = "TargetTrackingScaling"
  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }

    target_value = 10.0
  }
}


resource "aws_lb_listener_rule" "frontend" {
  listener_arn = data.aws_ssm_parameter.web_aws_lb_listener_arn.value
  priority     = 100

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.frontend.arn
  }

  condition {
    host_header {
      values =  ["web-${var.environment}.${var.zone_name}"]
    }
  }
}