# No provider here: this only reshapes data, so every target can share it.

terraform {
  required_version = ">= 1.9"
}

locals {
  roles = toset([for h in var.hosts : h.role])

  inventory = {
    all = {
      children = {
        for role in local.roles : role => {
          hosts = {
            for name, h in var.hosts : name => merge(
              {
                ansible_host    = h.address
                ansible_port    = h.ssh_port
                ansible_user    = h.ssh_user
                private_address = h.private_address
              },
              role == "lb" ? { service_url = var.service_url } : {},
            ) if h.role == role
          }
        }
      }
    }
  }
}
