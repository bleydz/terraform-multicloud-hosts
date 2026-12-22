# Runs against a mock provider: no Docker daemon needed. tests/docker-e2e.sh is the real thing.
mock_provider "docker" {
  mock_resource "docker_container" {
    defaults = {
      network_data = [{ ip_address = "172.30.0.5" }]
    }
  }
}

variables {
  ssh_public_key_path = "../../.keys/id_ed25519.pub"
}

run "outputs_and_ports" {
  assert {
    condition     = { for name, h in output.hosts : name => h.ssh_port } == { lb1 = 2221, web1 = 2222, web2 = 2223 }
    error_message = "Ports should follow the sorted host names."
  }

  assert {
    condition     = output.hosts.web1.private_address == "172.30.0.5"
    error_message = "private_address should be the container's address on the lab network."
  }

  assert {
    condition     = alltrue([for c in docker_container.host : alltrue([for p in c.ports : p.ip == "127.0.0.1"])])
    error_message = "Ports must be published on 127.0.0.1 only."
  }

  assert {
    condition     = yamldecode(output.ansible_inventory).all.children.lb.hosts.lb1.service_url == "http://127.0.0.1:8080"
    error_message = "The lb host must carry service_url."
  }
}

run "refuses_unknown_role" {
  command = plan

  variables {
    hosts = {
      lb1 = { role = "lb" }
      db1 = { role = "db" }
    }
  }

  expect_failures = [var.hosts]
}
