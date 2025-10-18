module "vpn" {
  source                 = "terraform-aws-modules/ec2-instance/aws"
  ami                    = data.aws_ami.vpn.id
  instance_type          = var.instance_type
  subnet_id              = local.subnet_id
  vpc_security_group_ids = [data.aws_ssm_parameter.vpn.value]
  create_security_group  = false
  key_name = aws_key_pair.deployer.key_name
  metadata_options = {
    http_endpoint               = "enabled"
    http_tokens                 = "optional" # ✅ Allows both IMDSv1 and IMDSv2
    http_put_response_hop_limit = 8
    instance_metadata_tags      = "enabled"
  }
  tags = merge(var.common_tags, var.ec2_tags,

    {
      Name = "${var.project_name}-${var.environment}-vpn"
    }

  )

}

resource "aws_key_pair" "deployer" {
  key_name   = "vpn"
  public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDwHA2eAVsZ2Wn6dYWagzJzfGLgjaUgia1m/c/oZvv1r venkat@LAPTOP-S49NT2HD"
}