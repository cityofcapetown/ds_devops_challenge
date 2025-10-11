# =========================================
# Stage 1: Builder (for clean dependency install)
# =========================================
FROM python:3.11-slim AS builder

# Set up environment
WORKDIR /app

# Install system dependencies required for building some Python packages
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    && rm -rf /var/lib/apt/lists/*

# Copy requirements
COPY resources/requirements.txt .

# Install dependencies to a temporary directory
RUN pip install --upgrade pip && \
    pip install --no-cache-dir --prefix=/install -r requirements.txt


# =========================================
# Stage 2: Final Runtime Image
# =========================================
FROM python:3.11-slim

# Set up working directory
WORKDIR /app

# Create a non-root user
RUN useradd -m appuser

# Copy installed packages from builder
COPY --from=builder /install /usr/local

# Copy the application code
COPY resources/flask_app.py .

# Environment variables
ENV PYTHONUNBUFFERED=1 \
    FLASK_ENV=production \
    PORT=5000

# Expose port
EXPOSE 5000

# Health check endpoint
HEALTHCHECK --interval=30s --timeout=10s --retries=3 CMD curl -f http://localhost:5000/health || exit 1

# Run as non-root user
USER appuser

# Use Gunicorn as the production WSGI server
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "flask_app:app", "--workers=3", "--threads=2", "--timeout=120"]
