# GCP target: each host is a Compute Engine instance with a public IP.

provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone

  default_labels = { project = var.name }
}

locals {
  ssh_user = "ops"

  lb_name     = one([for name, h in var.hosts : name if h.role == "lb"])
  service_url = "http://${local.hosts[local.lb_name].address}"

  hosts = {
    for name, h in var.hosts : name => {
      role            = h.role
      address         = google_compute_instance.host[name].network_interface[0].access_config[0].nat_ip
      ssh_port        = 22
      ssh_user        = local.ssh_user
      private_address = google_compute_instance.host[name].network_interface[0].network_ip
    }
  }
}

module "inventory" {
  source      = "../../modules/inventory"
  hosts       = local.hosts
  service_url = local.service_url
}

resource "google_compute_instance" "host" {
  for_each = var.hosts

  name         = "${var.name}-${each.key}"
  machine_type = var.instance_type
  tags         = ["${var.name}-${each.value.role}"]
  labels       = { role = each.value.role }

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2404-lts-amd64"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.this.id

    # An empty block asks for a temporary public IP.
    access_config {}
  }

  # The image's guest agent creates this user with sudo. Keys set on the whole project are
  # ignored, and OS Login is off because it would ignore the key given here.
  metadata = {
    ssh-keys               = "${local.ssh_user}:${trimspace(file(var.ssh_public_key_path))}"
    block-project-ssh-keys = "true"
    enable-oslogin         = "FALSE"
  }

  shielded_instance_config {
    enable_secure_boot = true
  }
}
