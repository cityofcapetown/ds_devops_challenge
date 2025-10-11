FROM python:3.11-slim

WORKDIR /app

RUN useradd -m admin && chown -R admin:admin /app

COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/usr/local -r requirements.txt

COPY . .

USER admin

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=5s CMD curl -f http://localhost:8000/health && curl -f http://localhost:8000/storage/health || exit 1

CMD ["gunicorn", "--bind", "0.0.0.0:8000", "--workers", "2", "app:app"]