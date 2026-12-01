# Stage 20.4 release regression

Baseline: deployed stage 20.3, commit a741b7dc14850bb34fb41feab207baf06248b7b3. Run existing regression workflow on this branch with an isolated disposable PostgreSQL database. No production writes or paid services. Required gates: Node tests, all migrations, SQL/HTTP integration, 1000-player load smoke, admin scenarios, backup restore drill, Chromium smoke. Physical Telegram iOS/Android and real Render load are separate gates. Do not claim a gate passed until its job logs confirm it.
