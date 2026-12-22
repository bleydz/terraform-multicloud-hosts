# Inputs that only the GCP target has.

variable "project_id" {
  description = "ID (not the name) of an existing project with billing and the Compute Engine API enabled."
  type        = string
}

variable "allowed_cidr" {
  description = "Where SSH and HTTP are allowed from, normally your own address as x.x.x.x/32."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.allowed_cidr)) && try(tonumber(split("/", var.allowed_cidr)[1]) >= 16, false)
    error_message = "Give an IPv4 range of /16 or smaller, such as 203.0.113.7/32. Opening SSH to the internet is refused."
  }
}

variable "region" {
  description = "GCP region."
  type        = string
  default     = "europe-west2"
}

variable "zone" {
  description = "Zone for the hosts. Must be in the region."
  type        = string
  default     = "europe-west2-a"
}

variable "instance_type" {
  description = "Compute Engine machine type (x86_64)."
  type        = string
  default     = "e2-micro"
}
