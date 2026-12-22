# Inputs that only the Azure target has.

variable "allowed_cidr" {
  description = "Where SSH and HTTP are allowed from, normally your own address as x.x.x.x/32."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.allowed_cidr)) && try(tonumber(split("/", var.allowed_cidr)[1]) >= 16, false)
    error_message = "Give an IPv4 range of /16 or smaller, such as 203.0.113.7/32. Opening SSH to the internet is refused."
  }
}

variable "location" {
  description = "Azure region."
  type        = string
  default     = "uksouth"
}

variable "instance_type" {
  description = "Azure VM size (x86_64)."
  type        = string
  default     = "Standard_B2ats_v2"
}
