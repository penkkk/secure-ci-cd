# Secure CI/CD и SBOM

Хакатонный прототип для кейса № 3. Пайплайн GitLab CI/CD собирает контейнер с FastAPI, формирует перечень компонентов ПО (SBOM), проверяет образ на известные уязвимости и требует явного запуска от непривилегированного пользователя в Dockerfile. На защищённой ветке `main` пайплайн подписывает проверенный образ и предлагает ручной деплой с проверкой подписи.

FastAPI здесь служит демонстрационным приложением. Эндпоинт `GET /` возвращает `{"status":"ok"}`.

## Локальный запуск

Для локального запуска перейдите в корень репозитория. Команды рассчитаны на ветку `main`.

```bash
docker build -t secure-ci-cd-api .
docker run -d --rm --name secure-ci-cd-api -p 127.0.0.1:8000:8000 secure-ci-cd-api
curl --fail http://127.0.0.1:8000/
```

Ожидаемый ответ — `{"status":"ok"}`. Финальный образ на базе Distroless запускает приложение с UID и GID `10001`. Остановить контейнер можно командой `docker stop secure-ci-cd-api`.

Тест и линтер можно запустить в виртуальном окружении Python 3.13.

```bash
python3.13 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements-dev.txt
python -m pytest --cov=src tests
python -m pylint src tests
```

## Пайплайн

| Этап | Что происходит |
| --- | --- |
| `lint` | Gitleaks ищет секреты в истории Git, Pylint проверяет код, Bandit проверяет исходники приложения. |
| `test` | Pytest проверяет `GET /` и выводит покрытие кода. |
| `build` | Rootless BuildKit публикует образ в GitLab Container Registry с тегом SHA коммита. Пайплайн сохраняет адрес образа с digest и формирует CycloneDX SBOM из Python-пакетов опубликованного образа. |
| `security` | Trivy сохраняет отчёт и SBOM всего образа. Уязвимость уровня `CRITICAL` с доступным исправлением блокирует пайплайн. Conftest с политикой OPA требует, чтобы последний `USER` в финальном этапе Dockerfile явно задавал ненулевые числовые UID и GID. |
| `sign` | В задании `sign-image` Cosign подписывает образ по digest через Sigstore с токеном GitLab OIDC. Задание доступно на защищённой `main`. |
| `deploy` | На защищённой `main` оператор запускает `deploy-job` вручную. Задание проверяет подпись Cosign и разворачивает тот же образ по digest на удалённом Docker-хосте через SSH. Контейнер запускается с UID и GID `10001`, без Linux capabilities и с `no-new-privileges`. |

### Артефакты GitLab CI

| Файл | Задание | Что содержит |
| --- | --- | --- |
| `image-ref.txt` | `build-job` | Адрес опубликованного образа с digest. |
| `evidence/sbom-python.json` | `build-job` | CycloneDX SBOM Python-пакетов с графом зависимостей. |
| `sbom.json` | `scan-image` | CycloneDX SBOM всего контейнерного образа. |
| `trivy-report.json` | `scan-image` | Полный отчёт о найденных уязвимостях. |
| `policy-report.json` | `check-container-user` | Результат проверки Dockerfile политикой OPA. |

В конфигурации задан срок хранения артефактов в 30 дней. `scan-image` и `check-container-user` публикуют сформированные отчёты и при ошибке проверки. Связь артефактов с задачами аттестации описана в [справке по доказательной базе ФСТЭК](FSTEC-EVIDENCE.md).

### Настройка в GitLab

- Включите GitLab Container Registry. Пайплайн использует встроенные переменные `CI_REGISTRY_*` для доступа к нему.
- Подключите Docker Runner с тегом `docker`. Для `build-job` нужен Runner с тегом `buildkit`, которому доступен сокет rootless BuildKit `/run/ledokol-buildkit/buildkitd.sock` внутри задания.
- Для подписи и деплоя защитите ветку `main`. Для деплоя задайте переменные `SSH_USER`, `SSH_HOST`, `SSH_PRIVATE_KEY` и `SSH_KNOWN_HOSTS` в настройках GitLab CI/CD. На удалённом хосте нужны Docker и право пользователя выполнять команды `sudo docker` без интерактивного запроса.
- Если запускаете пайплайн в другой копии проекта на GitLab, обновите `--certificate-identity` в задании `deploy-job` и при необходимости `--certificate-oidc-issuer` под новый адрес.

Конфигурация находится в [`.gitlab-ci.yml`](.gitlab-ci.yml). Для запуска этого пайплайна на GitHub понадобится перенести задания в GitHub Actions.

## Демонстрация

1. В прогоне на `main` откройте артефакты `build-job` и `scan-image`. В `evidence/sbom-python.json` можно показать связь FastAPI со Starlette, а в `trivy-report.json` — результаты проверки образа по digest из `image-ref.txt`.
2. Запустите пайплайн на ветке `demo/opa-error`, где финальный этап Dockerfile задаёт `USER 0:0`. Задание `check-container-user` должно завершиться ошибкой и сохранить причину в `policy-report.json`.

Если Conftest установлен, ту же проверку можно выполнить локально.

```bash
conftest test --policy policy Dockerfile
```
