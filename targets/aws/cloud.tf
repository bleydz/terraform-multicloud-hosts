# Inputs that only the AWS target has.

variable "allowed_cidr" {
  description = "Where SSH and HTTP are allowed from, normally your own address as x.x.x.x/32."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.allowed_cidr)) && try(tonumber(split("/", var.allowed_cidr)[1]) >= 16, false)
    error_message = "Give an IPv4 range of /16 or smaller, such as 203.0.113.7/32. Opening SSH to the internet is refused."
  }
}

variable "region" {
  description = "AWS region."
  type        = string
  default     = "eu-west-2"
}

variable "instance_type" {
  description = "EC2 instance type (x86_64)."
  type        = string
  default     = "t3.micro"
}
