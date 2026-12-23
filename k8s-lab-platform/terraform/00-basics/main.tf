terraform {
  required_version = ">= 1.9"
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
}

variable "team" {
  type    = string
  default = "data"
}

variable "services" {
  type    = set(string)
  default = ["api", "worker"]
}

resource "random_pet" "suffix" {
  length = 2
}

resource "local_file" "config" {
  for_each = var.services
  filename = "${path.module}/out/${each.key}.txt"
  content  = "team=${var.team}\nservice=${each.key}\nname=${each.key}-${random_pet.suffix.id}\n"
}

output "files" {
  value = [for file in local_file.config : file.filename]
}
