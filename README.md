# Secure CI/CD для FastAPI

Прототип кейса № 3: GitLab CI проверяет приложение, собирает образ, сохраняет CycloneDX SBOM и отчёт Trivy, применяет OPA-политику и только затем разрешает ручной деплой.

## Локальный запуск приложения

Нужен Docker. Из корня репозитория:

```sh
docker build -t ledokol-api .
docker run --rm -p 8000:8000 --name ledokol-api ledokol-api
curl http://localhost:8000/
```

Ожидаемый ответ: `{"status":"ok"}`. Образ запускает приложение от UID/GID `10001:10001`.

## Локальный GitLab Runner

Пайплайн управляется GitLab. Большинство заданий используют runner с тегом `docker`. Для `build-job` нужен runner с тегом `buildkit` и доступом к сокету rootless BuildKit `/run/ledokol-buildkit/buildkitd.sock`. Токен runner нельзя добавлять в репозиторий или пересылать в чат.

1. В GitLab откройте **Settings → CI/CD → Runners → Create project runner**, задайте тег `docker` и отключите запуск заданий без тега. Скопируйте одноразово показанный authentication token (`glrt-…`).
2. На компьютере с Docker выполните команды ниже. Вместо `TOKEN` вставьте токен только в локальный терминал. Каталог `runner-config` хранит регистрацию и должен оставаться вне Git.

```sh
mkdir -p runner-config
docker run -d --name ledokol-runner --restart unless-stopped \
  -v "$PWD/runner-config:/etc/gitlab-runner" \
  -v /var/run/docker.sock:/var/run/docker.sock \
  gitlab/gitlab-runner:alpine
docker exec -it ledokol-runner gitlab-runner register \
  --non-interactive --url https://gitlab.com --token 'TOKEN' \
  --executor docker --docker-image python:3.11-slim-bookworm
```

3. Проверьте, что в GitLab доступны runner с тегами `docker` и `buildkit`. После этого в настройках **только этого проекта** выключите instance runners и запустите пайплайн.

Если Docker Hub отвечает нестабильно, в `runner-config/config.toml` в секции `[runners.docker]` задайте `pull_policy = ["always", "if-not-present"]`. Runner сначала пытается обновить образ, а при сетевой ошибке использует локальную копию. На этом компьютере образы заданий уже сохранены. Настройка применяется автоматически после изменения файла.

Контейнер runner имеет доступ к Docker socket компьютера и фактически может управлять локальным Docker. Используйте отдельный компьютер или доверенный проект. Для остановки: `docker stop ledokol-runner`; для удаления контейнера: `docker rm ledokol-runner`.

## Этапы пайплайна

| Этап | Результат |
| --- | --- |
| `lint`, `test` | `pylint` и `pytest` проверяют код. |
| `build` | Rootless BuildKit публикует образ с тегом SHA коммита и сохраняет `image-ref.txt` с его digest. Из Python-пакетов этого образа формируется `evidence/sbom-python.json` с графом зависимостей. |
| `scan-image` | Trivy один раз анализирует образ, сохраняет полный `trivy-report.json` и `sbom.json` (CycloneDX); проверка готового SBOM останавливает пайплайн при исправимой уязвимости уровня `CRITICAL`. Для анализа образа установлен таймаут 15 минут. |
| `check-container-user` | Conftest/OPA проверяет, что финальный этап Dockerfile задаёт ненулевой числовой UID; результат сохраняется в `policy-report.json`. |
| `deploy` | Ручное задание доступно только после успешных проверок. Нужны CI-переменные `SSH_USER`, `SSH_HOST`, `SSH_PRIVATE_KEY`, `SSH_KNOWN_HOSTS` и настроенный удалённый Docker host. |

Отчёты двух security-заданий сохраняются как artifacts GitLab на 30 дней, включая неуспешный прогон. Не добавляйте токены и SSH-ключи в artifacts.

## Демонстрация для защиты

1. На обычном коммите покажите успешные `build-job`, `scan-image` и `check-container-user`. Скачайте `evidence/sbom-python.json` из артефактов `build-job` и покажите `components` и `dependencies`, например связь FastAPI со Starlette. Отчёт Trivy `trivy-report.json` и SBOM всего образа `sbom.json` доступны в артефактах `scan-image`.
2. В отдельной ветке временно замените `USER 10001:10001` в Dockerfile на `USER 0:0`. Пайплайн должен завершиться ошибкой в `check-container-user`, а `deploy` не должен стать доступным. Сохраните ссылку или скриншот неуспешного задания и его `policy-report.json`.
3. Верните безопасный `USER` и снова проверьте успешный запуск. Не сливайте демонстрационный плохой коммит в основную ветку.

Краткая связь артефактов с требованиями безопасной разработки описана в [FSTEC-EVIDENCE.md](FSTEC-EVIDENCE.md). Это прототип доказательной базы, а не подтверждение аттестации.
