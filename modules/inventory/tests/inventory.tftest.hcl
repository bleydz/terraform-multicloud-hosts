variables {
  service_url = "http://192.0.2.10"
  hosts = {
    web1 = { role = "web", address = "192.0.2.11", ssh_port = 22, ssh_user = "ops", private_address = "10.0.0.11" }
    lb1  = { role = "lb", address = "192.0.2.10", ssh_port = 2221, ssh_user = "ops", private_address = "10.0.0.10" }
  }
}

run "inventory_shape" {
  command = plan

  assert {
    condition     = toset(keys(yamldecode(output.ansible_inventory).all.children)) == toset(["web", "lb"])
    error_message = "The inventory must have exactly the groups web and lb."
  }

  assert {
    condition = yamldecode(output.ansible_inventory).all.children.web.hosts.web1 == {
      ansible_host    = "192.0.2.11"
      ansible_port    = 22
      ansible_user    = "ops"
      private_address = "10.0.0.11"
    }
    error_message = "web1 does not carry the agreed host variables."
  }

  assert {
    condition     = yamldecode(output.ansible_inventory).all.children.lb.hosts.lb1.service_url == "http://192.0.2.10"
    error_message = "The lb host must carry service_url."
  }

  assert {
    condition     = strcontains(output.ssh_config, "Host lb1\n  HostName 192.0.2.10\n  Port 2221\n  User ops\n")
    error_message = "ssh_config is missing the lb1 entry."
  }
}
