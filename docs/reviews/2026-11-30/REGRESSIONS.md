# Воспроизведение проверки

Пакет содержит production-дерево локальной интеграции и отдельные тестовые изменения. Ничего не исправляет в продукте и не отправляет в remote.

## Получить точное дерево

В каталоге распакованного ZIP:

```bash
git clone --branch review/combined ./combined.bundle ./sudur-review
cd sudur-review
git rev-parse HEAD
# Должен совпасть с evidence/combined-sha.txt из ZIP.
```

Flutter 3.50.0 из `.fvmrc`; `flutter` и `dart` должны быть из одного SDK. Зависимости получают обычным `flutter pub get` в корне. Нужны Linux SQLite shared library для host-тестов и системные требования Flutter. В нашей среде есть `libsqlite3.so.0`, но нет алиаса `libsqlite3.so`; создан отдельный каталог с symlink и передан `LD_LIBRARY_PATH`, исходники SQLite не менялись.

До патча можно повторить штатную проверку:

```bash
bash ../scripts/run-baseline.sh "$PWD" /tmp/sudur-baseline-logs
```

Затем применить **один** суммарный патч:

```bash
git apply --check ../patches/regressions.patch
git apply ../patches/regressions.patch
flutter analyze
bash ../scripts/run-regressions.sh "$PWD" /tmp/sudur-regression-logs
```

Раздельные app/audio_capture/content/storage.patch — альтернативы суммарному; не применять их поверх него. Для исходных отдельных PR контекст тестовых файлов может отличаться: переносить соответствующие тесты, не всю цепочку production-изменений. База патчей — c7a8b5b.

Ненулевой exit code REVIEW **ожидаем** на проверенной голове. Итог: 24 теста, 22 FAIL и 2 PASS. Один тест может доказывать несколько связных симптомов; 22 не равно числу всех замечаний в отчёте. Некоторые выводы подтверждены анализом цепочки вызовов и не имеют отдельного исполняемого теста. Это обозначено в REPORT.ru.md.

## Что проверяют тесты

| Тест (префикс REVIEW) | Связь с отчётом | Ожидание на проверенном коде |
|---|---|---|
| R24 invalid UTF-8 store | Старое Q2: корректный fallback | PASS |
| R24 concurrent accepts | F24.1: старый config не перетирает новый | FAIL |
| R27 worker death | F27.1: recorder остановлен при exit worker | FAIL |
| R27 in-flight snippet | F27.2: closeReview инвалидирует поздний ответ | FAIL |
| R28 corrupted v1 relationships | F28.1: испорченные связи отклоняются без замены данных | FAIL |
| R29 erase all | F29.5: внутренняя копия экспорта удалена вместе с данными | FAIL |
| R29 failed onboarding | F29.1: final failure не оставляет completed без профиля | FAIL |
| R29 no due material | F29.2: нет фиктивного passage без диапазона | FAIL |
| R33 replaying one result | F33.3: повторный commit не создаёт дубликат | FAIL |
| R33 partial hinted passage | F33.2: незавершённому отрывку не назначается rating | FAIL |
| R33 crossing midnight | F33.1: завершение сохраняет попытку вчерашней единицы | FAIL |
| R33 recognized text | F33.4: heardText не попадает в постоянную базу | FAIL |
| R33 passage transaction rolls back | НФ-21: поздняя ошибка записи откатывает session/events/attempt/state | PASS |
| R33 finishing settles | F33.7: worker failure завершает ожидающий finish | FAIL |
| R33 position tracking | F33.5: PositionUpdate не открывает hidden слово в test | FAIL |
| R33 first-letter hint | F33.5: firstLetter не рисуется как целое открытое слово | FAIL |
| R34 no speech | F34.2: notRead/непригодное аудио не считаются чистым чтением | FAIL |
| R34 disputing a mistake | F34.4: спор исключает неверную оценку FSRS | FAIL |
| R35 rapid answer taps | F35.1: два concurrent rate не создают две попытки | FAIL |
| R36 downloading a model | F36.2: после download сохраняется фиксированный режим упражнения | FAIL |
| R36 confirmed error | F36.1: hardSpot появляется до добровольного упражнения | FAIL |
| R37 failed junction | F37.1: неудачный стык не завершает обучение | FAIL |
| R38 reopening a lesson | F38.1: resume из сохранённого stepIndex | FAIL |
| R39 repeat from progress | F39.1/F33.1: диапазон без Today-step изменяет нужную единицу | FAIL |

Repository tests используют настоящие StorageService.memory, SQLite и канонический fixture-index. Чтец/слова не сочиняются. В fault-test намеренно подаётся невалидный UUID на поздней вставке: это детерминированный отказ транзакции, не симуляция физического power loss. Сценарий race config управляется Completer, не случайной задержкой. Audio worker tests создают isolate и настоящий request/response, но нативный рекордер подменён.

## Нативные проверки

Изначально 688 штатных тестов PASS и3SKIP. Затем выполнены и прошли:

- `loads real Silero VAD in the worker isolate`;
- `drains the native VAD queue over 20 accelerated synthetic minutes`;
- `loads and decodes in the worker isolate with a real model` (tiny).

VAD: URL и ожидаемый SHA в `app/lib/data/services/prototype_asset_installer.dart`, SHA фактического файла в evidence/vad-sha256.txt. Модель tiny загружена штатным `packages/asr_sherpa/tool/download_models.sh tiny`, revision a291b33fd5a31cc4f212363ee1ba2d56d9710b49. Eval metadata явно `notEvaluated`, `prototype`; запись корпуса не выдумана. Хеши реальных файлов в evidence/model-hashes.txt. Библиотека sherpa из установленной `sherpa_onnx_linux-2.0.1/linux/x64` должна быть доступна через LD_LIBRARY_PATH.

Команды (пути к моделям/SDK/кэшу заменить своими):

```bash
cd packages/audio_capture
SUDUR_SILERO_VAD_PATH=/path/silero_vad.onnx flutter test --reporter expanded --name 'loads real Silero|drains the native'
cd ../asr_sherpa
SUDUR_ASR_MODEL_DIR=/path/quran-asr-tiny flutter test --reporter expanded --plain-name 'loads and decodes in the worker isolate with a real model'
```

Это smoke/синтетические тесты исполнения на Linux, **не** подтверждение точности слов, человеческих ошибок, phone speed tier или Android/iOS интеграции. Все3первоначальных SKIP устранены этим отдельным прогоном, а не вычеркнуты из отчёта.

## Журналы

`tests-*.log` — первый baseline. Для app/storage/content_build итоговые успешные логи имеют суффикс `-sqlite-fixed`. `test-results.txt` содержит исходные ошибки и retry. `regression-*.log` — последние фактические красные прогоны. `analyze-with-regressions.log` — чистый анализатор тестового патча. `audio-real-vad-fixed.log`, `asr-real-tiny.log` — успешные нативные проверки; первый audio-real-vad.log показывает нехватку LD_LIBRARY_PATH и ожидаемые красные REVIEW, не новый defect.

Лишние ранние format-логи сохранены как рабочий след; окончательный format — `format-final.log`. APK в этом окружении не построен из-за отсутствия Android SDK, независимо от указанного владельцем сбоя Gradle в CI.
