# Azure target: each host is a Linux VM with a public IP.

# The subscription comes from ARM_SUBSCRIPTION_ID or, without it, the Azure CLI's current one.
provider "azurerm" {
  features {}
}

locals {
  ssh_user = "ops"
  tags     = { project = var.name }

  lb_name     = one([for name, h in var.hosts : name if h.role == "lb"])
  service_url = "http://${local.hosts[local.lb_name].address}"

  hosts = {
    for name, h in var.hosts : name => {
      role            = h.role
      address         = azurerm_public_ip.host[name].ip_address
      ssh_port        = 22
      ssh_user        = local.ssh_user
      private_address = azurerm_network_interface.host[name].private_ip_address
    }
  }
}

module "inventory" {
  source      = "../../modules/inventory"
  hosts       = local.hosts
  service_url = local.service_url
}

resource "azurerm_resource_group" "this" {
  name     = var.name
  location = var.location
  tags     = local.tags
}

resource "azurerm_linux_virtual_machine" "host" {
  for_each = var.hosts

  name                  = "${var.name}-${each.key}"
  computer_name         = each.key
  resource_group_name   = azurerm_resource_group.this.name
  location              = azurerm_resource_group.this.location
  size                  = var.instance_type
  network_interface_ids = [azurerm_network_interface.host[each.key].id]
  admin_username        = local.ssh_user # gets passwordless sudo
  tags                  = merge(local.tags, { role = each.value.role })

  disable_password_authentication = true

  admin_ssh_key {
    username   = local.ssh_user
    public_key = file(var.ssh_public_key_path)
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  # Do not start a host before its firewall rules are attached.
  depends_on = [azurerm_network_interface_security_group_association.host]
}
