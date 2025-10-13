# =========================================
# Stage 1: Builder
# =========================================
FROM python:3.11-slim AS builder

WORKDIR /app

# Install build dependencies
RUN apt-get update && \
    apt-get install -y --no-install-recommends build-essential curl && \
    rm -rf /var/lib/apt/lists/*

# Copy requirements and install to /install
COPY resources/requirements.txt .
RUN pip install --upgrade pip && \
    pip install --no-cache-dir --prefix=/install -r requirements.txt

# =========================================
# Stage 2: Final Runtime Image
# =========================================
FROM python:3.11-slim

WORKDIR /app

# Add a non-root user
RUN useradd -m appuser

# Copy installed packages from builder
COPY --from=builder /install /usr/local

# Copy application code
COPY resources/flask_app.py .

# Set environment variables
ENV PYTHONUNBUFFERED=1 \
    FLASK_DEBUG=0 \
    PORT=5000 \
    MINIO_ENDPOINT=minio:9000 \
    BUCKET_NAME=analytics-data \
    MINIO_ACCESS_KEY=minioadmin \
    MINIO_SECRET_KEY=minioadmin \
    MINIO_REGION=us-east-1

# Expose port
EXPOSE 5000

# Healthcheck: use a longer timeout to accommodate startup delays
HEALTHCHECK --interval=30s --timeout=10s --start-period=30s --retries=5 \
    CMD curl -f http://localhost:5000/health || exit 1

# Use non-root user
USER appuser

# Run Gunicorn with increased timeout to prevent WORKER TIMEOUT
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "4", "--timeout", "120", "flask_app:app"]
