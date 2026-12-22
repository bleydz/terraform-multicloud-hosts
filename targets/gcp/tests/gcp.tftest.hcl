# Plans and applies against a mock provider: no GCP project and no credentials needed.
# This proves the wiring and the rules below, not that GCP accepts them.
mock_provider "google" {
  mock_resource "google_compute_instance" {
    defaults = {
      network_interface = {
        network_ip    = "10.20.1.10"
        access_config = { nat_ip = "192.0.2.10" }
      }
    }
  }
}

variables {
  project_id   = "example-project"
  allowed_cidr = "203.0.113.7/32"
}

run "hosts_and_firewall" {
  # The contract the ansible-web-stack and fleetcheck repos rely on.
  assert {
    condition     = toset(keys(yamldecode(output.ansible_inventory).all.children.web.hosts)) == toset(["web1", "web2"])
    error_message = "The inventory should list both web hosts."
  }

  assert {
    condition = yamldecode(output.ansible_inventory).all.children.lb.hosts.lb1 == {
      ansible_host    = "192.0.2.10"
      ansible_port    = 22
      ansible_user    = "ops"
      private_address = "10.20.1.10"
      service_url     = "http://192.0.2.10"
    }
    error_message = "lb1 does not carry the agreed host variables."
  }

  assert {
    condition     = google_compute_firewall.ssh.source_ranges == toset(["203.0.113.7/32"])
    error_message = "SSH must only be open to allowed_cidr."
  }

  assert {
    condition     = google_compute_firewall.web_http.source_tags == toset(["demo-lb"])
    error_message = "Web hosts must take HTTP from the load balancer only."
  }

  assert {
    condition     = alltrue([for i in google_compute_instance.host : i.metadata["block-project-ssh-keys"] == "true"])
    error_message = "Project-wide SSH keys must not work on these hosts."
  }

  assert {
    condition     = { for name, i in google_compute_instance.host : name => i.labels.role } == { web1 = "web", web2 = "web", lb1 = "lb" }
    error_message = "Every instance needs a role label for the Ansible dynamic inventory."
  }
}

run "refuses_ssh_from_anywhere" {
  command = plan

  variables {
    allowed_cidr = "0.0.0.0/0"
  }

  expect_failures = [var.allowed_cidr]
}

run "refuses_two_load_balancers" {
  command = plan

  variables {
    hosts = {
      lb1 = { role = "lb" }
      lb2 = { role = "lb" }
    }
  }

  expect_failures = [var.hosts]
}
