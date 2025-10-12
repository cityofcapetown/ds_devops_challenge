# =========================================
# Stage 1: Builder
# =========================================
FROM python:3.11-slim AS builder
WORKDIR /app
RUN apt-get update && apt-get install -y --no-install-recommends build-essential && rm -rf /var/lib/apt/lists/*
COPY resources/requirements.txt .
RUN pip install --upgrade pip && pip install --no-cache-dir --prefix=/install -r requirements.txt

# =========================================
# Stage 2: Final Runtime Image
# =========================================
FROM python:3.11-slim
WORKDIR /app
RUN useradd -m appuser
COPY --from=builder /install /usr/local
COPY resources/flask_app.py .
COPY resources/entrypoint.sh .
RUN chmod +x entrypoint.sh

ENV PYTHONUNBUFFERED=1 FLASK_ENV=production PORT=5000

EXPOSE 5000

HEALTHCHECK --interval=30s --timeout=10s --retries=3 CMD curl -f http://localhost:5000/health || exit 1

USER appuser
ENTRYPOINT ["./entrypoint.sh"]