resource "google_compute_network" "this" {
  name                    = var.name
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "this" {
  name          = var.name
  network       = google_compute_network.this.id
  ip_cidr_range = "10.20.1.0/24"
}

# Rules attach to hosts by network tag. Anything not allowed here is refused:
# a new VPC network has no inbound rules, and outbound is open by default.
resource "google_compute_firewall" "ssh" {
  name          = "${var.name}-ssh"
  description   = "SSH from allowed_cidr"
  network       = google_compute_network.this.id
  source_ranges = [var.allowed_cidr]
  target_tags   = ["${var.name}-web", "${var.name}-lb"]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

resource "google_compute_firewall" "lb_http" {
  name          = "${var.name}-lb-http"
  description   = "HTTP from allowed_cidr"
  network       = google_compute_network.this.id
  source_ranges = [var.allowed_cidr]
  target_tags   = ["${var.name}-lb"]

  allow {
    protocol = "tcp"
    ports    = ["80"]
  }
}

resource "google_compute_firewall" "web_http" {
  name        = "${var.name}-web-http"
  description = "HTTP from the load balancer"
  network     = google_compute_network.this.id
  source_tags = ["${var.name}-lb"]
  target_tags = ["${var.name}-web"]

  allow {
    protocol = "tcp"
    ports    = ["80"]
  }
}
