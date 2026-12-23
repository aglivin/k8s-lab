FROM python:3.13.18-slim-trixie
WORKDIR /dbt
ENV PYTHONUNBUFFERED=1 DBT_SEND_ANONYMOUS_USAGE_STATS=false DBT_USE_COLORS=false DBT_PROFILES_DIR=/dbt
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
RUN dbt parse && chown -R 10001:10001 /dbt
USER 10001
