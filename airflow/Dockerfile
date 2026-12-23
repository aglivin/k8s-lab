ARG DBT_IMAGE=dbt-shop:0.1.0
FROM ${DBT_IMAGE} AS dbt

FROM apache/airflow:3.2.2-python3.12
COPY requirements.txt /requirements.txt
RUN pip install --no-cache-dir "apache-airflow==3.2.2" -r /requirements.txt
COPY --from=dbt /dbt/target/manifest.json /opt/airflow/manifests/shop.json
COPY dags /opt/airflow/dags
