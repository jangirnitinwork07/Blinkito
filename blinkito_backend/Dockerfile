# Blinkito API - container image for Google Cloud Run
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PORT=8080

WORKDIR /app

COPY requirements.txt .
RUN pip install -r requirements.txt

COPY app ./app

# Run as an unprivileged user
RUN useradd --create-home --uid 10001 blinkito && chown -R blinkito /app
USER blinkito

EXPOSE 8080

# Cloud Run injects $PORT. One worker per instance: the WebSocket hub (app/realtime.py) is in-memory.
CMD exec uvicorn app.main:app --host 0.0.0.0 --port ${PORT} --workers 1 \
    --proxy-headers --forwarded-allow-ips="*" --timeout-keep-alive 75
