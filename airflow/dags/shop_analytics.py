from datetime import datetime, timedelta

from airflow.providers.cncf.kubernetes.secret import Secret
from cosmos import DbtDag, ExecutionConfig, ProfileConfig, ProjectConfig, RenderConfig
from cosmos.constants import ExecutionMode, LoadMode, TestBehavior
from kubernetes.client import models as k8s

DBT_IMAGE = "dbt-shop:0.1.0"
DBT_PROJECT_IN_POD = "/dbt"
MANIFEST_IN_AIRFLOW = "/opt/airflow/manifests/shop.json"
MEMORY = "{{ params.memory }}"

credentials = [
    Secret("env", "CLICKHOUSE_USER", "clickhouse-credentials", "username"),
    Secret("env", "CLICKHOUSE_PASSWORD", "clickhouse-credentials", "password"),
]

resources = k8s.V1ResourceRequirements(
    requests={"cpu": "100m", "memory": MEMORY},
    limits={"memory": MEMORY},
)

shop_analytics = DbtDag(
    dag_id="shop_analytics",
    schedule=None,
    start_date=datetime(2026, 1, 1),
    catchup=False,
    is_paused_upon_creation=False,
    max_active_runs=1,
    max_active_tasks=3,
    params={"memory": "512Mi"},
    default_args={"retries": 1, "retry_delay": timedelta(seconds=20)},
    project_config=ProjectConfig(manifest_path=MANIFEST_IN_AIRFLOW, project_name="shop"),
    profile_config=ProfileConfig(
        profile_name="shop",
        target_name="lab",
        profiles_yml_filepath=f"{DBT_PROJECT_IN_POD}/profiles.yml",
    ),
    render_config=RenderConfig(
        load_method=LoadMode.DBT_MANIFEST,
        test_behavior=TestBehavior.BUILD,
        should_detach_multiple_parents_tests=True,
    ),
    execution_config=ExecutionConfig(
        execution_mode=ExecutionMode.KUBERNETES,
        dbt_project_path=DBT_PROJECT_IN_POD,
    ),
    operator_args={
        "image": DBT_IMAGE,
        "image_pull_policy": "IfNotPresent",
        "namespace": "airflow",
        "labels": {"app": "dbt"},
        "secrets": credentials,
        "container_resources": resources,
        "get_logs": True,
        "on_finish_action": "keep_pod",
        "startup_timeout_seconds": 180,
    },
)
