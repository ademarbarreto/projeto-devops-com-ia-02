# syntax=docker/dockerfile:1.7

# ---------- builder: resolve as dependências com uv a partir do uv.lock ----------
FROM python:3.12.16-slim-trixie AS builder

COPY --from=ghcr.io/astral-sh/uv:0.13.15 /uv /usr/local/bin/uv

ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never \
    UV_PROJECT_ENVIRONMENT=/opt/venv

WORKDIR /app

COPY pyproject.toml uv.lock .python-version ./
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --frozen --no-dev --no-install-project

# ---------- runtime: só o interpretador, o venv e o código ----------
FROM python:3.12.16-slim-trixie AS runtime

ARG VERSION=dev
ARG COMMIT_SHA=unknown
LABEL org.opencontainers.image.title="encontros-tech" \
      org.opencontainers.image.description="Divulgação de eventos de tecnologia" \
      org.opencontainers.image.source="https://hub.docker.com/r/fabricioveronez/evento-encontros-tech" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${COMMIT_SHA}"

ENV PATH="/opt/venv/bin:${PATH}" \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    SERVICE_VERSION="${VERSION}" \
    PORT=8000 \
    WEB_CONCURRENCY=2

RUN groupadd --system --gid 1001 app && \
    useradd --system --uid 1001 --gid app --no-create-home --shell /usr/sbin/nologin app

COPY --from=builder /opt/venv /opt/venv

WORKDIR /app
COPY --chown=app:app src/ ./

USER app

EXPOSE 8000

# /metrics não toca o banco: o healthcheck reflete o processo, não a dependência
HEALTHCHECK --interval=30s --timeout=3s --start-period=15s --retries=3 \
  CMD ["python", "-c", "import os, urllib.request; urllib.request.urlopen(f\"http://127.0.0.1:{os.environ.get('PORT', '8000')}/metrics\", timeout=2)"]

ENTRYPOINT ["gunicorn"]
CMD ["--bind", "0.0.0.0:8000", "--access-logfile", "-", "--error-logfile", "-", "main:app"]
