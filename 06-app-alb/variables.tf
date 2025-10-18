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

variable "app-alb_tags" {
    default = {}
  
}