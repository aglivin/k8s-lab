locals {
  namespaces = toset(["lessons", "shop", "streaming", "analytics", "airflow"])
}

resource "kubernetes_namespace_v1" "team" {
  for_each = local.namespaces
  metadata {
    name = each.key
    labels = {
      "managed-by" = "terraform"
    }
  }
}
