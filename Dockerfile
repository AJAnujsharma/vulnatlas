# Multi-stage Dockerfile for VulnAtlas ingester (Container App Job)
FROM python:3.12-slim AS base

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

# OS deps for lxml + tls
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
        ca-certificates \
        libxml2 \
        libxslt1.1 \
        tini \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Install Python deps first for better layer caching
COPY requirements.txt pyproject.toml ./
COPY src ./src
RUN pip install --upgrade pip && pip install . "vulnatlas[azure] @ ."

# Default data/out dirs (overridable). In Azure these are ephemeral inside the
# container; the upload step pushes artifacts to Blob.
ENV VULNATLAS_LOG_LEVEL=INFO

ENTRYPOINT ["/usr/bin/tini", "--", "vulnatlas"]
CMD ["--all", "--nvd-api", "--nvd-window-days", "7", "--epss-source", "api-filter", "--upload-blob"]
