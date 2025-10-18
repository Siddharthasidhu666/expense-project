variable "common_tags" {
  default = {
    Project     = "expense"
    Environment = "dev"
    Terraform   = "true"
  }
}

variable "project_name" {
  default = "expense"

}



variable "environment" {
  default = "dev"

}

variable "ec2_tags" {
    default = {}
  
}

variable "instance_type" {
  default = "t2.micro"

}

