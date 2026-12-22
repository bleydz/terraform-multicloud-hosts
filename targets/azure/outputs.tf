# Shared by every target. scripts/check-contract.sh fails if the copies differ.

output "hosts" {
  description = "The hosts, keyed by name."
  value       = local.hosts
}

output "service_url" {
  description = "Where the load balancer answers once something is deployed on it."
  value       = local.service_url
}

output "ansible_inventory" {
  description = "Ansible inventory in YAML."
  value       = module.inventory.ansible_inventory
}

output "ssh_config" {
  description = "OpenSSH client config for the hosts."
  value       = module.inventory.ssh_config
}
