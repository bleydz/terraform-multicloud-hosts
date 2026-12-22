# Docker target: each host is a container running systemd and sshd.

provider "docker" {}

variable "ssh_port_base" {
  description = "Host names are sorted and given ports from here up: 2221, 2222, ..."
  type        = number
  default     = 2221
}

variable "http_port" {
  description = "Port on 127.0.0.1 that forwards to port 80 on the load balancer."
  type        = number
  default     = 8080
}

locals {
  names     = sort(keys(var.hosts))
  ssh_ports = { for i, name in local.names : name => var.ssh_port_base + i }

  service_url = "http://127.0.0.1:${var.http_port}"

  # 127.0.0.1 and a published port, not the container's IP: Docker Desktop does not route to those.
  hosts = {
    for name, h in var.hosts : name => {
      role            = h.role
      address         = "127.0.0.1"
      ssh_port        = local.ssh_ports[name]
      ssh_user        = "ops"
      private_address = docker_container.host[name].network_data[0].ip_address
    }
  }
}

module "inventory" {
  source      = "../../modules/inventory"
  hosts       = local.hosts
  service_url = local.service_url
}

resource "docker_network" "this" {
  name = var.name
}

resource "docker_image" "host" {
  name = "${var.name}-host:local"

  build {
    context = "${path.module}/image"
  }

  # Rebuild when the Dockerfile changes.
  triggers = {
    dockerfile = filesha256("${path.module}/image/Dockerfile")
  }
}

resource "docker_container" "host" {
  for_each = var.hosts

  name     = "${var.name}-${each.key}"
  hostname = each.key
  image    = docker_image.host.image_id

  # systemd needs these to run as PID 1. Fine for a lab, not a production pattern.
  privileged    = true
  cgroupns_mode = "private"
  tmpfs         = { "/run" = "" }
  stop_signal   = "SIGRTMIN+3"

  # Do not return until the image's health check says SSH is up.
  wait = true

  networks_advanced {
    name = docker_network.this.name
  }

  ports {
    ip       = "127.0.0.1"
    internal = 22
    external = local.ssh_ports[each.key]
  }

  dynamic "ports" {
    for_each = each.value.role == "lb" ? [var.http_port] : []
    content {
      ip       = "127.0.0.1"
      internal = 80
      external = ports.value
    }
  }

  upload {
    file    = "/home/ops/.ssh/authorized_keys"
    content = file(var.ssh_public_key_path)
  }
}
