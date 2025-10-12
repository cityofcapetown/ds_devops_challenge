FROM python:3.14-slim

WORKDIR /app

COPY resources/requirements.txt .
COPY resources/flask_app.py .

RUN pip install --no-cache-dir -r /app/requirements.txt

EXPOSE 5000

CMD ["python", "/app/flask_app.py"]
