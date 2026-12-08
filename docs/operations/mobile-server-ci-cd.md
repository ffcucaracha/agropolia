# GitHub Actions: Android APK и серверный выпуск Агрополии

Этот документ описывает два независимых workflow:

- **Android APK** (.github/workflows/android-apk.yml): сборка debug APK для тестов или подписанного release APK для ручной загрузки в RuStore.
- **Deploy backend and frontend to server** (.github/workflows/server-deploy.yml): ручная доставка исходников по SSH, сборка Docker-образов **на сервере**, миграции и перезапуск через compose.prod.yaml.

Оба процесса используют текущий main и утверждённый production Compose. Настройка секретов и первый запуск на реальном сервере выполняются отдельно. Workflow ничего не публикует в RuStore автоматически.

## 1. Android APK

В репозитории Capacitor 8; действующий applicationId — **ru.rivc.agropolia** (не ru.agropolia.app). Каталог apps/client/android пока исключён из Git: CI генерирует его командой npx cap add android, затем npx cap sync android. Для будущих нативных изменений рекомендуется принять native-проект в Git и больше не пересоздавать его при сборке.

### Отладочная сборка

После merge workflow в main откройте GitHub → Actions → **Android APK** → **Run workflow**. Выберите ветку main, build_type = debug и version_code = 1. Сборка установит Node 24, JDK 21, Android SDK 36, проверит TypeScript и тесты, соберёт React и debug APK. В разделе Artifacts появится agropolia-debug.apk (срок хранения 14 дней). Это тестовая сборка, **не** релиз для RuStore.

Для PR с изменением apps/client автоматически выполняется debug-сборка. Секреты подписи для неё не требуются.

### Подписанный release для RuStore Alpha

1. Сгенерируйте release-keystore локально через Android Studio (или keytool). Сохраните keystore, пароли и резервную копию **вне GitHub репозитория**. Для всех следующих обновлений используйте тот же ключ подписи.
2. GitHub → Settings → Environments → создайте **android-release**. Ограничьте deployment веткой main и по возможности включите обязательное согласование.
3. В secrets окружения android-release добавьте:
   - ANDROID_KEYSTORE_BASE64 — содержимое JKS/PKCS12 в base64 одной строкой;
   - ANDROID_KEY_ALIAS — alias ключа;
   - ANDROID_KEYSTORE_PASSWORD — пароль keystore;
   - ANDROID_KEY_PASSWORD — пароль ключа.
4. Установите переменную ANDROID_API_BASE_URL, например **https://195.19.209.119/api/v1**. По умолчанию в workflow используется указанный вами адрес; он станет публичным значением в APK. Не помещайте секреты в VITE-переменные. Перед тестами подтвердите TLS сертификат по IP и фактическую доступность API с телефона.
5. Для новой видимой версии сначала измените version в apps/client/package.json. Она служит одновременно Android versionName и web-версией в API.
6. Откройте Actions → Android APK → Run workflow из main, build_type = release. Для первой версии version_code = 1, для второго опубликованного APK 2, затем 3 и так далее: **versionCode должен расти**.
7. GitHub Actions соберёт APK, подпишет его через apksigner и проверит подпись. В Artifacts будут **agropolia-release.apk** и SHA256SUMS.txt. Подписанный APK вручную загружаете в RuStore Alpha для четырёх приглашённых тестировщиков.

Примечание: Android build успешен ≠ Android приложение полностью работает. Сейчас CORS backend настроен только на AGROPOLIA_WEB_ORIGIN, а Capacitor Android WebView может посылать Origin: https://localhost. Backend уже разрешает https://localhost через AGROPOLIA_ANDROID_ORIGIN (по умолчанию https://localhost), вместе с AGROPOLIA_WEB_ORIGIN. Добавлен интеграционный CORS preflight test. После merge необходимо реально пересобрать и развернуть backend; сам APK пересобирать для исправления CORS не нужно. На Android обязателен доверенный HTTPS сертификат, поддерживающий IP-адрес в SAN. Не отключайте проверку TLS ради тестов.

## 2. Первичная настройка сервера

**195.19.209.119 указан как адрес сайта, но SSH-хост может быть другим.** В GitHub надо ввести реальный SSH endpoint и порт.

На Linux-сервере установите Docker Engine, Docker Compose v2, rsync и настройте внешнее HTTPS-проксирование на production frontend (по умолчанию 127.0.0.1:8080). Создайте отдельного deploy-пользователя с доступом к Docker и каталогу релизов. Важно: права доступа к docker socket очень высокие — ограничьте вход по SSH и держите ключ отдельно.

Пример однократной подготовки:

    sudo mkdir -p /opt/agropolia/shared /opt/agropolia/releases
    sudo chown -R DEPLOY_USER:DEPLOY_USER /opt/agropolia
    sudo chmod 700 /opt/agropolia/shared

Создайте на сервере **/opt/agropolia/shared/.env.production** по образцу .env.production.example и заполните production секреты JWT, OTP, PostgreSQL, SMTP, S3 и AGROPOLIA_WEB_ORIGIN=https://195.19.209.119. Установите chmod 600. **Файл не загружается из GitHub, не переносится rsync и не перезаписывается при выпуске.** Production конфигурация требует работающих SMTP и приватного S3.

Создайте отдельную пару SSH ed25519 для CI. Публичный ключ поместите в authorized_keys deploy-пользователя. Проверьте fingerprint SSH host key через доверенный административный канал и создайте known_hosts-запись. Не используйте StrictHostKeyChecking=no.

В GitHub → Settings → Environments → **production** желательно включить required reviewers и разрешить deployment только из main.

| Тип | Имя | Назначение |
|---|---|---|
| Variable | SERVER_SSH_HOST | Реальный SSH адрес сервера, возможно 195.19.209.119 |
| Variable | SERVER_SSH_USER | Пользователь деплоя |
| Variable | SERVER_SSH_PORT | Порт SSH, по умолчанию 22 |
| Variable | SERVER_DEPLOY_PATH | Корневая папка, по умолчанию /opt/agropolia |
| Secret | SERVER_SSH_PRIVATE_KEY | Приватный SSH ключ GitHub Actions |
| Secret | SERVER_SSH_KNOWN_HOSTS | **Проверенная**, заранее закреплённая SSH host key запись |

GitHub-hosted runner должен иметь возможность подключиться к SSH. Если сервер не принимает подключения из интернета, используйте доверенный VPN / self-hosted runner вместо открытия порта всем.

## 3. Выпуск backend + web frontend на сервер

1. Merge проверенного кода в main.
2. GitHub → Actions → **Deploy backend and frontend to server** → **Run workflow**, ветка **main**, confirmation = **DEPLOY**.
3. Если настроен GitHub Environment production, подтвердите job.
4. Runner отправляет **ровно выбранный SHA** в /opt/agropolia/releases/ША через SSH и rsync. Секреты и .git не отправляются.
5. Серверный скрипт scripts/deploy/deploy-server.sh подключает общий .env.production, валидирует Docker Compose, **строит backend-api, backend-worker, client прямо на сервере**.
6. Поднимает PostgreSQL/Redis/NATS, выполняет alembic upgrade head, запускает новые API, worker и frontend и проверяет API readiness и nginx.
7. Только после успешных проверок переключает /opt/agropolia/current на каталог нового релиза. PostgreSQL и NATS volumes остаются на месте.

Обратите внимание: при неуспехе после запуска контейнеров current не переключится, но контейнеры уже могут быть обновлены. **Это не автоматический rollback.** Нужны мониторинг, backup PostgreSQL и совместимые миграции (expand/contract). Никогда не используйте docker compose down -v для отката.

Порт 443, DNS, TLS-сертификат, reverse proxy и production .env **не настраиваются** workflow. Публичную доступность https://195.19.209.119/ необходимо проверить после первого запуска.

## 4. До первой продакшен-проверки

- Проверить хотя бы один debug APK на физическом Android: HTTPS, email OTP, refresh сессии и создание поля.
- Проверить CORS для native origin, корректное сохранение offline-наблюдения и обновление APK без потери локальной очереди.
- Проверить подпись release APK и совпадение сертификата с предыдущей версией.
- Сделать backup БД до серверной выкладки и проверить /health/ready, основные API и web через внешний HTTPS.
- Подтвердить совместимость старых Android APK с новым backend и не повышать AGROPOLIA_ANDROID_MINIMUM_SUPPORTED_VERSION преждевременно.

**Статус:** workflow и инструкция подготовлены; реальные секреты, доступ по SSH, выпуск APK и production deployment требуют отдельной конфигурации и проверки.

## Диагностика Failed to fetch в Android APK

1. Сервер должен отвечать на `https://195.19.209.119/api/v1/config/auth` с телефона; адрес и порт 443 должны быть доступны в мобильной сети.
2. На backend CORS разрешает `AGROPOLIA_WEB_ORIGIN` и `AGROPOLIA_ANDROID_ORIGIN=https://localhost`. Проверка preflight: `curl -i -X OPTIONS https://195.19.209.119/api/v1/auth/otp/request -H 'Origin: https://localhost' -H 'Access-Control-Request-Method: POST' -H 'Access-Control-Request-Headers: content-type,x-client-platform,x-client-version'`. Ожидается 200 и `access-control-allow-origin: https://localhost`.
3. TLS сертификат на сервере должен содержать IP SAN `195.19.209.119`, быть действительным и иметь цепочку доверия Android. Никогда не используйте отключение проверки сертификатов или `android:usesCleartextTraffic=true` для решения этой ошибки.
4. После внесения server-side исправления выполните deployment backend. Если CORS появился, но запросы всё ещё падают, проверяйте в Chrome DevTools remote debugging Android WebView конкретную ошибку Network/Console (например `net::ERR_CERT_AUTHORITY_INVALID`).
