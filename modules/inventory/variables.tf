variable "hosts" {
  description = "Hosts as built by a target, keyed by name."
  type = map(object({
    role            = string # web or lb
    address         = string # how you reach it over SSH
    ssh_port        = number
    ssh_user        = string
    private_address = string # how the other hosts reach it
  }))
}

variable "service_url" {
  description = "URL the load balancer will answer on."
  type        = string
}
