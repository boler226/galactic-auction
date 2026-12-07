# syntax=docker/dockerfile:1

# Apply Debian package updates in the base shared by the build and runtime stages.
FROM python:3.12-slim AS base

RUN apt-get update \
    && apt-get upgrade -y \
    && rm -rf /var/lib/apt/lists/*

# ---------- Builder (install dependencies into a virtualenv) ----------
FROM base AS builder

ENV PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /build
COPY requirements.txt .
RUN python -m venv /opt/venv \
    && /opt/venv/bin/pip install -r requirements.txt

# ---------- Runtime (only the venv + application code) ----------
FROM base AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH"

WORKDIR /code

# run as a non-root user
RUN useradd --create-home --uid 1000 appuser

COPY --from=builder /opt/venv /opt/venv
COPY --chown=appuser:appuser . .

USER appuser
ARG APP_VERSION=0.3.0
ENV APP_VERSION=${APP_VERSION}
EXPOSE 8000

# apply migrations, then start the server (exec = uvicorn gets SIGTERM directly)
CMD ["sh", "-c", "alembic upgrade head && exec uvicorn app.main:app --host 0.0.0.0 --port 8000"]
