resource "random_password" "postgres" {
  length  = 24
  special = false
}

resource "random_password" "clickhouse" {
  length  = 24
  special = false
}

resource "kubernetes_secret_v1" "postgres" {
  metadata {
    name      = "postgres-credentials"
    namespace = kubernetes_namespace_v1.team["shop"].metadata[0].name
  }
  data = {
    username = "shop"
    password = random_password.postgres.result
    database = "shop"
  }
}

resource "kubernetes_secret_v1" "clickhouse" {
  for_each = toset(["analytics", "airflow"])
  metadata {
    name      = "clickhouse-credentials"
    namespace = kubernetes_namespace_v1.team[each.key].metadata[0].name
  }
  data = {
    username = "analytics"
    password = random_password.clickhouse.result
    database = "shop"
  }
}
