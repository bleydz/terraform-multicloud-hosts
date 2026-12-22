resource "azurerm_virtual_network" "this" {
  name                = var.name
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  address_space       = ["10.20.0.0/16"]
  tags                = local.tags
}

resource "azurerm_subnet" "this" {
  name                 = var.name
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = ["10.20.1.0/24"]
}

# One group per role. Azure's built-in rules already refuse everything else from the internet
# and allow traffic inside the virtual network, which is how the load balancer reaches web hosts.
resource "azurerm_network_security_group" "role" {
  for_each = toset(["web", "lb"])

  name                = "${var.name}-${each.key}"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  tags                = local.tags
}

resource "azurerm_network_security_rule" "ssh" {
  for_each = azurerm_network_security_group.role

  name                        = "ssh"
  description                 = "SSH from allowed_cidr"
  resource_group_name         = azurerm_resource_group.this.name
  network_security_group_name = each.value.name
  priority                    = 100
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_address_prefix       = var.allowed_cidr
  source_port_range           = "*"
  destination_address_prefix  = "*"
  destination_port_range      = "22"
}

resource "azurerm_network_security_rule" "lb_http" {
  name                        = "http"
  description                 = "HTTP from allowed_cidr"
  resource_group_name         = azurerm_resource_group.this.name
  network_security_group_name = azurerm_network_security_group.role["lb"].name
  priority                    = 110
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_address_prefix       = var.allowed_cidr
  source_port_range           = "*"
  destination_address_prefix  = "*"
  destination_port_range      = "80"
}

resource "azurerm_public_ip" "host" {
  for_each = var.hosts

  name                = "${var.name}-${each.key}"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  allocation_method   = "Static"
  tags                = local.tags
}

resource "azurerm_network_interface" "host" {
  for_each = var.hosts

  name                = "${var.name}-${each.key}"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  tags                = local.tags

  ip_configuration {
    name                          = "main"
    subnet_id                     = azurerm_subnet.this.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.host[each.key].id
  }
}

resource "azurerm_network_interface_security_group_association" "host" {
  for_each = var.hosts

  network_interface_id      = azurerm_network_interface.host[each.key].id
  network_security_group_id = azurerm_network_security_group.role[each.value.role].id
}
