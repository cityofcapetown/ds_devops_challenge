FROM python:3.9

RUN apt-get update && apt-get install -y build-essential && apt install python3-dev libpq-dev -y

WORKDIR /app

COPY requirements.txt .
RUN pip3 install -r requirements.txt

COPY flask_app.py .

CMD [ "python3", "flask_app.py" ]