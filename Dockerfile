FROM python:3.13-slim-trixie AS build

WORKDIR /build
COPY requirements.txt .
RUN python -m pip install --no-cache-dir --target=/opt/python -r requirements.txt

FROM gcr.io/distroless/python3-debian13:nonroot

WORKDIR /app
ENV PYTHONPATH=/opt/python

COPY --from=build /opt/python /opt/python
COPY src/ ./src/

EXPOSE 8000
USER 10001:10001

ENTRYPOINT ["/usr/bin/python", "-m", "uvicorn"]
CMD ["src.app:app", "--host", "0.0.0.0", "--port", "8000"]
