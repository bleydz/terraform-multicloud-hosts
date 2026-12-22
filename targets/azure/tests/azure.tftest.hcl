# Plans and applies against a mock provider: no Azure subscription and no credentials needed.
# This proves the wiring and the rules below, not that Azure accepts them.
mock_provider "azurerm" {
  # The provider checks the format of these IDs, so random mock strings are not enough.
  mock_resource "azurerm_subnet" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/demo/providers/Microsoft.Network/virtualNetworks/demo/subnets/demo"
    }
  }

  mock_resource "azurerm_network_security_group" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/demo/providers/Microsoft.Network/networkSecurityGroups/demo"
    }
  }

  mock_resource "azurerm_public_ip" {
    defaults = {
      id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/demo/providers/Microsoft.Network/publicIPAddresses/demo"
      ip_address = "192.0.2.10"
    }
  }

  mock_resource "azurerm_network_interface" {
    defaults = {
      id                 = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/demo/providers/Microsoft.Network/networkInterfaces/demo"
      private_ip_address = "10.20.1.10"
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
      ansible_user    = "ops"
      private_address = "10.20.1.10"
      service_url     = "http://192.0.2.10"
    }
    error_message = "lb1 does not carry the agreed host variables."
  }

  assert {
    condition     = alltrue([for r in azurerm_network_security_rule.ssh : r.source_address_prefix == "203.0.113.7/32"])
    error_message = "SSH must only be open to allowed_cidr."
  }

  assert {
    condition     = azurerm_network_security_rule.lb_http.network_security_group_name == "demo-lb"
    error_message = "HTTP from outside must only be open on the load balancer."
  }

  assert {
    condition     = alltrue([for vm in azurerm_linux_virtual_machine.host : vm.disable_password_authentication])
    error_message = "Password logins must be off."
  }

  assert {
    condition     = { for name, vm in azurerm_linux_virtual_machine.host : name => vm.tags.role } == { web1 = "web", web2 = "web", lb1 = "lb" }
    error_message = "Every VM needs a role tag for the Ansible dynamic inventory."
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
