FROM ghcr.io/astral-sh/uv:0.12.22 AS uv

FROM python:3.13.18-slim-trixie AS build
COPY --from=uv /uv /bin/uv
WORKDIR /srv
COPY pyproject.toml uv.lock ./
RUN UV_LINK_MODE=copy uv sync --frozen --no-dev --no-install-project

FROM python:3.13.18-slim-trixie
WORKDIR /srv
ENV PATH=/srv/.venv/bin:$PATH PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
COPY --from=build /srv/.venv .venv
COPY app app
COPY migrations migrations
USER 10001
CMD ["uvicorn", "--factory", "app.main:create_app", "--host", "0.0.0.0", "--port", "8000", "--timeout-keep-alive", "120", "--timeout-graceful-shutdown", "20"]
