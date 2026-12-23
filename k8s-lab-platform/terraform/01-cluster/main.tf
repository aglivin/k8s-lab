terraform {
  required_version = ">= 1.9"
  required_providers {
    kind = {
      source  = "tehcyx/kind"
      version = "~> 0.13"
    }
  }
}

variable "cluster_name" {
  type    = string
  default = "k8s-lab"
}

variable "worker_count" {
  type    = number
  default = 2
}

variable "http_port" {
  type    = number
  default = 8080
}

resource "kind_cluster" "lab" {
  name            = var.cluster_name
  wait_for_ready  = true
  kubeconfig_path = pathexpand("~/.kube/config")

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    node {
      role = "control-plane"
      extra_port_mappings {
        container_port = 30080
        host_port      = var.http_port
        listen_address = "127.0.0.1"
      }
    }

    dynamic "node" {
      for_each = range(var.worker_count)
      content {
        role = "worker"
      }
    }
  }
}

output "context" {
  value = "kind-${kind_cluster.lab.name}"
}
