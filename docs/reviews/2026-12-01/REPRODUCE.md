# Как повторить проверку

## Собрать ровно проверенное состояние

Нужны Git, Python 3.12, Flutter 3.50.0 / Dart 3.14, Linux x86_64. Для акустики — ffmpeg, NumPy 2.3.5, SciPy 1.17.0, системный libsqlite3 (включая libsqlite3.so, например пакет libsqlite3-dev), native sherpa-onnx из pub. Для Android/iOS сборок отдельно нужны соответствующие SDK/устройства; этот архив их успешную приёмку не подтверждает.

В исходном клоне Sudur получить main и PR refs (только fetch). Затем проверить SHA против `integration/manifest.json`. Скрипт интеграции намеренно не подменяет изменившиеся головы: ему нужны именно указанные объекты. Если PR уже обновился, получить закреплённый SHA из доступной истории, не использовать новую голову молча.

```bash
git fetch origin main
# Повторить для каждого N из integration/manifest.json:
git fetch origin refs/pull/N/head:refs/review/dec01/prN
python /path/to/package/scripts/integrate.py --source /path/to/Sudur --destination /path/to/Sudur-dec01-local
```

Скрипт работает только с новой destination, не пушит, проверяет дерево после каждого merge. Итоговое дерево обязано быть `56f729de6172e1c0e4813a842e00d492b310650c`; SHA локальных merge-коммитов может отличаться из-за автора/времени. Полные разрешения конфликтов сохранены в integration. Не применять их к произвольно обновлённым веткам.

## Исходный набор и новые регрессии

Сначала на чистом объединении: `flutter pub get --enforce-lockfile`, `dart format --output=none --set-exit-if-changed .`, `flutter analyze`, `bash tools/check_deps.sh`; затем команды test из AGENTS.md/CI для каждого workspace-пакета. В исходном состоянии ожидается **один** штатный fail: content/config_test сверяет новые параметры ТЗ. Исходные REVIEW/AUD тесты должны проходить. Для native ASR/VAD задать SUDUR_ASR_MODEL_DIR на private/models/quran-asr-small, SUDUR_SILERO_VAD_PATH на silero_vad.onnx и LD_LIBRARY_PATH на native sherpa/libsqlite3. Три теста, которые без этих переменных пропускаются, в этом ревью отдельно выполнены успешно (в том числе 20 ускоренных синтетических минут VAD queue).

```bash
git apply --check /path/to/package/patches/regressions.patch
git apply /path/to/package/patches/regressions.patch
```

Запуск новых проверок из корней пакетов:

```text
packages/content: dart test test/config_test.dart --name DEC01 --reporter expanded
packages/follow: dart test test/dec01_regression_test.dart --reporter expanded
packages/storage: flutter test test/data_archive_test.dart --name DEC01 --reporter expanded
tools/eval: dart test test/dec01_regression_test.dart --reporter expanded
app: flutter test test/ui/read/view_models/dec01_regression_test.dart test/ui/read/views/dec01_semantics_test.dart --reporter expanded
app: flutter test test/data/models/dec01_failure_reason_test.dart --reporter expanded
app: flutter test test/data/repositories/app_user_repository_test.dart --name DEC01 --reporter expanded
```

Ожидаемый исход до исправлений: **16 fail, 3 pass**, падения assertions, не compile/load. Это намеренно красные регрессии; после исправлений все должны позеленеть с теми же ожиданиями. Проверки test/recall checkpoint и история с/без partial содержат положительные контроли.

`run_new_regressions.py` — точный использованный runner; путь репозитория задаётся REVIEW_REPO, путь Flutter задаётся REVIEW_FLUTTER_BIN, native libs — LD_LIBRARY_PATH. Значения по умолчанию соответствуют машине этого ревью. Его журналы в каталоге пакета будут заменены; для повторения сначала скопировать архив в рабочую папку. `compare_tests.py` — использованное сравнение с сохранёнными локальными файлами 30.11; для независимого сравнения нужны оригинальные регрессии из того архива/коммитов. Результат текущего сравнения сохранён в results.

Уточнения ТЗ применяются отдельно:

```bash
git apply --check --unidiff-zero /path/to/package/patches/spec-clarifications.patch
git apply --unidiff-zero /path/to/package/patches/spec-clarifications.patch
```

Файлы ТЗ в проверенном main и объединении одинаковы до этого патча. Production-исправлений дефектов в архиве нет: это задания Opus, а не скрытые изменения ревьюера.

## Повторить акустический прогон

Для замера использовать отдельную чистую копию собранного дерева; регрессии/документационные патчи ему не нужны. `host-compatibility.patch` меняет только импорт аннотации immutable: foundation → meta. Без него новый №49 делает Dart CLI зависимым от dart:ui. Meta уже есть в разрешённом pub graph как транзитивная зависимость; этот host patch не является готовым production dependency patch. Все алгоритмы, пороги и runtime код остаются проверенными. `harness-clock.patch` объясняет адаптацию прежнего стенда к периодическому таймеру QA2; полный стенд уже в audio/scripts.

```bash
python -m pip install -r /path/to/package/audio/scripts/requirements.txt
python /path/to/package/audio/scripts/reproduce.py \
  --repo /path/to/Sudur-dec01-audio \
  --output /path/to/new-audio-output \
  --private /path/to/private-audio-cache \
  --flutter /path/to/flutter/bin/flutter
```

Для автоматического сравнения добавить `--previous /path/to/full-local-audio-audit-2026-11-30`. Публичные числовые таблицы прошлого раунда уже включены в audio/previous-2026-11-30; полный старый каталог требуется compare_rounds для некоторых дополнительных агрегатов из локальных трасс. Таблицы текущего сравнения уже вычислены и включены.

Скрипт скачивает ASR с закреплённых ревизий HF через скрипты репозитория, проверяет SHA, скачивает EveryAyah только в private, воспроизводит монтаж по каноническим ключам и токеновым временам, сверяет **477 SHA PCM-входов**. Если источники/декодер/монтаж дали другой SHA, прогон останавливается: это уже другой корпус. Репозиторий и каталоги private/output не публиковать. Выходная папка должна быть новой.

Далее идут исходные 30.11 конфиги, 24 комбинации (2 модели × 3 паузы × 2 partial × 2 VAD silence), затем **последовательно** производительность и реальный темп, включая два кандидата 500/1000/10 и 700/500/10. Accuracy-прогоны могут работать вдвоём; их wall time не является измерением скорости телефона. Не запускать другую тяжёлую нагрузку во время serial/performance/realtime. Контрольные времена/память зависят от CPU/версий библиотек, точные миллисекунды не обязаны повториться.

Новый замер этого ревью использовал уже сохранённые входы 30.11, не пересоздавал монтаж. Полный fresh-download wrapper проверен синтаксически, а не повторным скачиванием всех файлов; собственно все акустические команды исполнены на проверенном frozen corpus. Интеграционный сборщик проверен полным повторным запуском. Это разные уровни проверки, не смешивать их.

## Что лежит в архиве

- REPORT / FINDINGS / CLOSURE-MATRIX / TASKS: решения и задания.
- AUDIO-REPORT и audio/results: сводки, каждая запись/вариант, исходный и новый раунд.
- audio/traces: только события с ключами слов, качество, тайминги и итоги. Гипотезы, ASR token strings и распознанные хеш-последовательности из этих публичных трасс исключены. Для полного повторного расчёта И-2 нужно локально запустить стенд.
- audio/frozen-inputs: рецепты/идентификаторы/метаданные, не аудио.
- integration, patches, logs, evidence: точное состояние, тесты, доказательства и воспроизведение.
- MANIFEST.sha256 / PACKAGE-CHECK.txt: контроль целостности и состава.

Ни модели, ни записи, ни распознанный текст, ни арабский текст в ZIP не входят. Не добавлять private каталоги к коммитам или к пересылаемому архиву.
