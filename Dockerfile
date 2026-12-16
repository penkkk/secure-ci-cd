
ARG SBOM_SOURCE=build

FROM python:3.13-slim-trixie AS python-base

FROM python-base AS build

WORKDIR /build
COPY requirements.txt .
RUN python -m pip install --no-cache-dir --target=/opt/python -r requirements.txt

FROM ${SBOM_SOURCE} AS sbom-source

FROM python-base AS python-sbom
RUN python -m venv /tmp/sbom-tool \
    && /tmp/sbom-tool/bin/pip install --no-cache-dir cyclonedx-bom==9.0.2

COPY --from=sbom-source /opt/python /opt/python
RUN python -m venv --without-pip /tmp/sbom-app \
    && app_site=$(/tmp/sbom-app/bin/python -c 'import sysconfig; print(sysconfig.get_path("purelib"))') \
    && printf '%s\n' /opt/python > "$app_site/runtime.pth" \
    && /tmp/sbom-tool/bin/cyclonedx-py environment /tmp/sbom-app/bin/python \
        --spec-version 1.7 --output-reproducible --output-file /sbom-python.json

FROM scratch AS sbom-export
COPY --from=python-sbom /sbom-python.json /sbom-python.json

FROM gcr.io/distroless/python3-debian13:nonroot

WORKDIR /app
ENV PYTHONPATH=/opt/python

COPY --from=build /opt/python /opt/python
COPY src/ ./src/

EXPOSE 8000
USER 10001:10001

ENTRYPOINT ["/usr/bin/python", "-m", "uvicorn"]
CMD ["src.app:app", "--host", "0.0.0.0", "--port", "8000"]
