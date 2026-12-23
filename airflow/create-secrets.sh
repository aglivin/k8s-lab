#!/bin/bash
set -euo pipefail

KUBECTL="kubectl --context kind-k8s-lab -n airflow"

if $KUBECTL get secret airflow-secrets >/dev/null 2>&1; then
  echo "secret airflow-secrets exists, nothing to do"
  exit 0
fi

db_password=$(openssl rand -hex 16)
$KUBECTL create secret generic airflow-secrets --from-env-file=/dev/stdin <<EOF
admin-password=$(openssl rand -hex 12)
fernet-key=$(openssl rand -base64 32 | tr '+/' '-_')
api-secret-key=$(openssl rand -hex 32)
jwt-secret=$(openssl rand -hex 32)
db-password=$db_password
connection=postgresql://airflow:$db_password@airflow-postgres:5432/airflow
EOF
