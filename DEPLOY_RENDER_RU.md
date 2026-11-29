# Закрытая бета: Render

1. Распаковать архив в приватный GitHub-репозиторий. Не добавлять секреты и резервные копии.
2. Render → New → Blueprint → выбрать репозиторий. Проверить Free / Frankfurt. Не добавлять платные ресурсы.
3. Заполнить DATABASE_URL (Supabase session pooler, порт 5432, TLS с проверкой сертификата, отдельная ограниченная серверная роль; не postgres), BOT_TOKEN, BETA_TELEGRAM_IDS, MINI_APP_URL (ссылка t.me на бота или Mini App). WEBHOOK_SECRET создаётся Render автоматически. ENABLE_STARS остаётся 0.
4. До запуска проверить доступ ограниченной роли и соответствие миграций настоящему архиву. Не запускать db:install поверх существующей базы.
5. После запуска проверить /health и открыть HTTPS URL. В BotFather настроить Main Mini App URL или menu button на адрес Render. Токен вводить только в секреты Render.
6. Проверить регистрацию разрешённого Telegram ID, генерацию, повтор запроса, APORIA и отказ неразрешённому ID. Затем нагрузочные и восстановительные тесты. Не открывать публичный доступ до проверки.

APP_ORIGIN автоматически берётся из RENDER_EXTERNAL_URL, если не задан явно. Free может засыпать. Зависимости пока без lockfile: перед публичным выпуском зафиксировать проверенные версии. Реальное развёртывание ещё не выполнено.

Документация: https://render.com/docs/blueprint-spec ; https://render.com/docs/free ; https://supabase.com/docs/guides/database/connecting-to-postgres
