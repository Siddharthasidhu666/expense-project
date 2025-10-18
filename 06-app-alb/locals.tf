locals {
    subnet_id = split(",", data.aws_ssm_parameter.private_subnet_ids.value)
}