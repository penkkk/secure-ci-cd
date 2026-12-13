FROM python:3.11.4-slim-buster

WORKDIR /app

COPY requirements.txt requirements.txt
RUN pip install --no-cache-dir -r requirements.txt

COPY src src
COPY entrypoint.sh entrypoint.sh
RUN chmod +x entrypoint.sh \
    && groupadd --gid 10001 app \
    && useradd --uid 10001 --gid 10001 --no-create-home app

EXPOSE 8000

USER 10001:10001
CMD ["bash", "entrypoint.sh"]
