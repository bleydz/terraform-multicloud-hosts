# Shared by every target. scripts/check-contract.sh fails if the copies differ.

variable "name" {
  description = "Prefix for everything this creates. Also used as the project tag."
  type        = string
  default     = "demo"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,19}$", var.name))
    error_message = "Use 1-20 lowercase letters, digits or hyphens, starting with a letter."
  }
}

variable "hosts" {
  description = "Hosts to create, keyed by name. role is web or lb."
  type        = map(object({ role = string }))
  default = {
    web1 = { role = "web" }
    web2 = { role = "web" }
    lb1  = { role = "lb" }
  }

  validation {
    condition     = alltrue([for h in var.hosts : contains(["web", "lb"], h.role)])
    error_message = "Each host's role must be web or lb."
  }

  validation {
    condition     = length([for h in var.hosts : h if h.role == "lb"]) == 1
    error_message = "Exactly one host must have the role lb."
  }
}

variable "ssh_public_key_path" {
  description = "Public key to install on every host. make keys creates the default one."
  type        = string
  default     = "../../.keys/id_ed25519.pub"
}
