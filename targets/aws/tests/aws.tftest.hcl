# Plans and applies against a mock provider: no AWS account and no credentials needed.
# This proves the wiring and the rules below, not that AWS accepts them.
mock_provider "aws" {
  mock_resource "aws_instance" {
    defaults = {
      public_ip  = "192.0.2.10"
      private_ip = "10.20.1.10"
    }
  }
}

variables {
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
      ansible_user    = "ubuntu"
      private_address = "10.20.1.10"
      service_url     = "http://192.0.2.10"
    }
    error_message = "lb1 does not carry the agreed host variables."
  }

  assert {
    condition     = alltrue([for i in aws_instance.host : i.metadata_options[0].http_tokens == "required"])
    error_message = "Instance metadata must need a session token."
  }

  assert {
    condition     = alltrue([for i in aws_instance.host : i.root_block_device[0].encrypted])
    error_message = "Root disks must be encrypted."
  }

  assert {
    condition     = alltrue([for r in aws_vpc_security_group_ingress_rule.ssh : r.cidr_ipv4 == "203.0.113.7/32"])
    error_message = "SSH must only be open to allowed_cidr."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.web_http.cidr_ipv4 == null
    error_message = "Web hosts must take HTTP from the load balancer's group, not from an address range."
  }

  assert {
    condition     = { for name, i in aws_instance.host : name => i.tags.role } == { web1 = "web", web2 = "web", lb1 = "lb" }
    error_message = "Every instance needs a role tag for the Ansible dynamic inventory."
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
