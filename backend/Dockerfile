FROM python:3.12-slim

WORKDIR /app

COPY requirements-railway.txt .
RUN pip install --no-cache-dir -r requirements-railway.txt

COPY . .

ENV HOST=0.0.0.0
EXPOSE 8000

CMD ["python", "-u", "start_server.py"]
