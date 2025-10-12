FROM python:3.14-slim AS base

WORKDIR /app

COPY resources/requirements.txt .
COPY resources/flask_app.py .

RUN groupadd -r appuser && useradd -r -g appuser -m appuser
RUN chown -R appuser:appuser /app && chmod -R 755 /app

USER appuser

FROM base AS builder

RUN pip install --no-cache-dir --user -r /app/requirements.txt

FROM base

COPY --from=builder /home/appuser/.local /home/appuser/.local

ENV PATH=/home/appuser/.local/bin:$PATH

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:5000/health').read()" || exit 1

EXPOSE 5000

ENTRYPOINT ["gunicorn", "flask_app:app", \
                "--bind", "0.0.0.0:5000", \
                "--workers"]
CMD ["4"]
