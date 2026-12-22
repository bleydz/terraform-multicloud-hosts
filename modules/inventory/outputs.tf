output "ansible_inventory" {
  description = "Ansible inventory in YAML."
  value       = yamlencode(local.inventory)
}

output "ssh_config" {
  description = "OpenSSH client config, so 'ssh -F <file> web1' works."
  value = join("\n", [
    for name, h in var.hosts : <<-EOT
      Host ${name}
        HostName ${h.address}
        Port ${h.ssh_port}
        User ${h.ssh_user}
    EOT
  ])
}
