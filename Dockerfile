FROM python:3.14-slim

WORKDIR /app

COPY resources/requirements.txt .
COPY resources/flask_app.py .

RUN groupadd -r appuser && useradd -r -g appuser -m appuser
RUN chown -R appuser:appuser /app && chmod -R 755 /app

USER appuser

RUN pip install --no-cache-dir --user -r /app/requirements.txt

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:5000/health').read()" || exit 1

EXPOSE 5000

CMD ["python", "/app/flask_app.py"]
