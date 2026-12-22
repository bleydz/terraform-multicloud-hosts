# AWS target: each host is an EC2 instance with a public IP.

provider "aws" {
  region = var.region

  default_tags {
    tags = { project = var.name }
  }
}

locals {
  lb_name     = one([for name, h in var.hosts : name if h.role == "lb"])
  service_url = "http://${aws_instance.host[local.lb_name].public_ip}"

  hosts = {
    for name, h in var.hosts : name => {
      role            = h.role
      address         = aws_instance.host[name].public_ip
      ssh_port        = 22
      ssh_user        = "ubuntu" # set by Canonical's image
      private_address = aws_instance.host[name].private_ip
    }
  }
}

module "inventory" {
  source      = "../../modules/inventory"
  hosts       = local.hosts
  service_url = local.service_url
}

# Canonical publishes the current Ubuntu 24.04 AMI ID for each region here.
data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

resource "aws_key_pair" "this" {
  key_name   = var.name
  public_key = file(var.ssh_public_key_path)
}

resource "aws_instance" "host" {
  for_each = var.hosts

  ami                    = data.aws_ssm_parameter.ubuntu.insecure_value
  instance_type          = var.instance_type
  key_name               = aws_key_pair.this.key_name
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.role[each.value.role].id]

  # Session tokens only: stops a web app flaw being used to read instance metadata.
  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name = "${var.name}-${each.key}"
    role = each.value.role
  }

  # The route must exist before the host tries to reach the package mirrors.
  depends_on = [aws_route_table_association.public]

  # A newer AMI should not silently replace running hosts.
  lifecycle {
    ignore_changes = [ami]
  }
}
