module "backend" {
  source                 = "terraform-aws-modules/ec2-instance/aws"
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = local.private_subnetid
  vpc_security_group_ids = [data.aws_ssm_parameter.backend.value]
  create_security_group  = false
  metadata_options = {
    http_endpoint               = "enabled"
    http_tokens                 = "optional" # ✅ Allows both IMDSv1 and IMDSv2
    http_put_response_hop_limit = 8
    instance_metadata_tags      = "enabled"
  }
  tags = merge(var.common_tags, var.ec2_tags,

    {
      Name = "${var.project_name}-${var.environment}-backend"
    }

  )

}

module "records" {
  source  = "terraform-aws-modules/route53/aws//modules/records"
  version = "~> 3.0"

  zone_name = "sidthu.xyz"

  records = [
    {
      name = "backend-${var.environment}"
      type = "A"
      ttl  = 1
      records = [
        module.backend.private_ip
      ]
    },
  ]

}

resource "null_resource" "backend" {
  # Changes to any instance of the cluster requires re-provisioning
  triggers = {
    instance_id = module.backend.id
  }
  connection {
    type        = "ssh"
    user        = "ec2-user"
    password =    "DevOps321"
    host        = module.backend.private_ip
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

resource "aws_ec2_instance_state" "backend" {
  instance_id = module.backend.id
  state       = "stopped"
  depends_on = [ null_resource.backend ]
}

resource "aws_ami_from_instance" "backend" {
  name               = "${var.project_name}-${var.environment}-backend"
  source_instance_id = module.backend.id
  depends_on = [ aws_ec2_instance_state.backend ]
}

resource "null_resource" "backend_delete" {
    triggers = {
      instance_id = module.backend.id # this will be triggered everytime instance is created
    }

    connection {
        type     = "ssh"
        user     = "ec2-user"
        password = "DevOps321"
        host     = module.backend.private_ip
    }

    provisioner "local-exec" {
        command = "aws ec2 terminate-instances --instance-ids ${module.backend.id} --region us-east-1"
    } 

    depends_on = [ aws_ami_from_instance.backend ]
}

resource "aws_lb_target_group" "backend" {
  name     = "${var.project_name}-${var.environment}-backend-tg"
  port     = 8080
  protocol = "HTTP"
  vpc_id   = data.aws_ssm_parameter.vpc_id.value

  health_check {
    path                = "/health"
    port                = 8080
    protocol            = "HTTP"
    healthy_threshold   = 2
    unhealthy_threshold = 2
    matcher             = "200"
  }
}

resource "aws_launch_template" "backend" {
  name = "${var.project_name}-${var.environment}-backend"

  image_id = aws_ami_from_instance.backend.id
  instance_initiated_shutdown_behavior = "terminate"
  update_default_version = true

  instance_type = "t2.micro"

  metadata_options  {
    http_endpoint               = "enabled"
    http_tokens                 = "optional" # ✅ Allows both IMDSv1 and IMDSv2
    http_put_response_hop_limit = 8
    instance_metadata_tags      = "enabled"
  }


  vpc_security_group_ids = [data.aws_ssm_parameter.backend.value]
  user_data = base64encode(file("${path.module}/start.sh"))


  tag_specifications {
    resource_type = "instance"

    tags = {
      Name = "${var.project_name}-${var.environment}-backend"
    }
  }
}

resource "aws_autoscaling_group" "backend" {
  name                      = "${var.project_name}-${var.environment}-backend"
  max_size                  = 5
  min_size                  = 1
  health_check_grace_period = 60
  health_check_type         = "ELB"
  desired_capacity          = 1
  vpc_zone_identifier       = split(",", data.aws_ssm_parameter.private_subnet_ids.value)
  target_group_arns = [aws_lb_target_group.backend.arn]
  launch_template {
    id      = aws_launch_template.backend.id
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
    value               = "${var.project_name}-${var.environment}-backend"
    propagate_at_launch = true
  }

  timeouts {
    delete = "15m"
  }

}



resource "aws_autoscaling_policy" "backend" {

  name                   = "${var.project_name}-${var.environment}-backend"
  autoscaling_group_name = aws_autoscaling_group.backend.name
  policy_type            = "TargetTrackingScaling"
  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }

    target_value = 10.0
  }
}


resource "aws_lb_listener_rule" "backend" {
  listener_arn = data.aws_ssm_parameter.aws_lb_listener_arn.value
  priority     = 100

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.backend.arn
  }

  condition {
    host_header {
      values =  ["backend.app-${var.environment}.${var.zone_name}"]
    }
  }
}