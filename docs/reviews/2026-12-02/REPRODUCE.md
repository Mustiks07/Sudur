# Воспроизведение третьей проверки

## Целостность и среда

Из распакованной папки: `sha256sum -c MANIFEST.sha256`. SHA256 всего ZIP — в соседнем файле `.zip.sha256`. Архив содержит только текстовые артефакты; приватный corpus/models/full traces остаётся за его пределами.

Использованы Linux x86_64, CPU quota 4, Python 3.12.14, Flutter 3.50.0 / Dart 3.14, NumPy 2.3.5 / SciPy 1.17.0, ffmpeg, sherpa_onnx_linux 2.0.1, системная sqlite3. Для native-тестов нужен `libsqlite3.so` (например libsqlite3-dev) и каталог sherpa `linux/x64` в LD_LIBRARY_PATH. Точные модели/канон/VAD — audio/evidence/model-canon-sha256.json, закреплённые HF revisions — AUDIO-REPORT.md. Android SDK/Xcode в этой среде отсутствуют.

## Ровно то же объединение

Исходный clone должен иметь доступ на чтение репозитория. Скрипт получает недостающие точные SHA через fetch; не пушит и не меняет удалённые ветки. Destination должна быть новой.

```bash
python /path/to/package/scripts/integrate.py \
  --repo /path/to/Sudur \
  --out /path/to/Sudur-third-review
```

После каждого merge сверяется дерево из integration/manifest.json. Неожиданный конфликт останавливает выполнение. Записанные разрешения конфликтов применимы только к указанным головам. Итоговое дерево после форматирования: `21ce787e77867f28b657d2f88213268419be6d27`. SHA самих локальных merge-коммитов может отличаться из-за времени/автора. Скрипт полностью повторно выполнен в независимом worktree: logs/integration-reproduction.log. Он проверяет применимость, но **не применяет** регресс-патч.

## Штатные проверки, затем новые красные тесты

Сначала в чистом объединении, до добавления патча:

```bash
export PATH=/path/to/flutter/bin:$PATH
# Добавить native libraries в LD_LIBRARY_PATH при необходимости.
flutter pub get --enforce-lockfile
python /path/to/package/scripts/check_all.py \
  --repo /path/to/Sudur-third-review --out /path/to/fresh-check-output
```

Ожидаются format/analyze/deps/reference eval и 849 PASS, три SKIP без native-переменных. Для отдельных native-тестов задать `SUDUR_ASR_MODEL_DIR=/private/models/quran-asr-small` и `SUDUR_SILERO_VAD_PATH=/private/models/silero_vad.onnx`; команды/имена тестов видны в logs/native-asr.log и native-audio.log. В этом ревью три пропущенных теста реально выполнены: итог 852 уникальных PASS.

Далее:

```bash
git apply --check /path/to/package/patches/regressions.patch
git apply /path/to/package/patches/regressions.patch
FLUTTER=/path/to/flutter/bin/flutter DART=/path/to/flutter/bin/dart \
AUDIT_NATIVE_LIBS=/path/to/native/libs \
python /path/to/package/scripts/run_regressions.py \
  --repo /path/to/Sudur-third-review --out /path/to/fresh-regression-output
```

Ожидаются **10 FAIL на assertions**, код runner=1. Это правильный исход на проверенных головах. После исправлений все десять должны пройти без изменения ожиданий. Четыре использованных запуска — results/new-regression-status.json; файлы dec02-content/follow/app/eval.log. Затем повторить формат/анализатор и весь штатный набор. Не заменять старые проверки новыми.

Сравнение старых 54 регрессий: scripts/compare_tests.py и results/original-tests-comparison.json. Для независимого повторения нужны прежние локальные деревья/патчи из 30.11 и 01.12; сравниваются тела и assertions, игнорируя форматирование и перенос теста между файлами. Это сравнение не считается доказательством качества production само по себе.

Дополнительный producer-consumer контроль: после генерации build/eval/reference/report.json выполнить из app `flutter test /path/to/package/scripts/producer_consumer_test.dart --reporter expanded`. Он передаёт **настоящий сгенерированный JSON** валидатору и ожидает режим Г. Этот тест прошёл отдельно.

## Повторить слуховой аудит

Использовать ещё один чистый worktree того же итогового дерева. Стенд добавляется в packages/audio_capture/tool; production-код не меняется, прежний foundation→meta shim больше не нужен. Требуется доступ к публичным источникам и достаточно локального диска. Записи/модели/ASR-фингерпринты не коммитить, не отправлять и не включать в пересылаемый архив.

```bash
python -m pip install -r /path/to/package/audio/scripts/requirements.txt
python /path/to/package/audio/scripts/reproduce.py \
  --repo /path/to/Sudur-third-audio \
  --output /path/to/new-round3-output \
  --private /path/to/private-audio-cache \
  --flutter /path/to/flutter/bin/flutter \
  --previous /path/to/full-private-audio-rerun-2026-12-01
```

`--previous` нужен для парных таблиц. Для самого нового прогона его можно опустить; прежние публичные числовые результаты находятся в audio/previous-2026-12-01. При отсутствии прежних приватных трасс сравнить эти таблицы; восстановить старый приватный прогон можно старым архивом 01.12. Никакие старые гипотезы не вложены в новый ZIP.

Скрипт скачивает модели через закреплённые repo scripts и проверяет их SHA, готовит EveryAyah/монтажи по ключам канона и проверяет **все 477 SHA PCM**. Несовпадение останавливает замер, потому что это уже другой корпус. Для полного пересоздания используются прежние рецепты и неизменные final-выравнивания: в текущем прогоне все 906 изолированных результатов совпали с 01.12. Для ещё не проверенного SHA модели/источника не продолжать молча.

После подготовки идут **38 accuracy batches**, затем **12 последовательных performance/realtime batches**. Итого 50. Исторические конфиги в scripts служат рецептами; исполненный список — evidence/planned-batches.json и results/control-status.json. Accuracy может выполняться в два процесса; его wall time не считается производительностью. Во время serial-контролей не запускать другую инференс-нагрузку. Времена CPU/RSS могут отличаться на другой машине; ключи, события и состав входов должны быть сопоставимы.

Новый ограничитель очереди не допускает послать целый длинный аят одним acceptAudio, как делал старый изолированный контроль. Стенд теперь отправляет его блоками не длиннее maxPartialWindowMs с drain между блоками, но сохраняет одну окончательную транскрипцию. Это только транспорт теста, не изменение VAD или production. Патч audio/evidence/host-harness-compatibility.patch. Проверка эквивалентности всех 906 финалов — audio/results/round3-isolated-equivalence.csv. Full-pipeline ветка как прежде подаёт кадры и в этой адаптации не нуждалась.

Сохранилась экспериментальная метка rulesVersion=5980013 внутри стенда 01.12: это фиксированная fixture-метка, **не SHA исполняемого дерева** и не выпускной идентификатор. Реальный SHA — audio/evidence/host.json и integration/manifest.json. На выявленный дефект runtime identity T46.2 эта метка не влияет: он проверен отдельным тестом реальной app-фабрики.

Обёртка fresh-download адаптирована и проверена синтаксически; повторное скачивание всего корпуса этой обёрткой не запускалось. Реальный новый замер выполнялся на уже замороженных входах после сверки SHA, все 50 команд/выходов проверены. Это разные уровни проверки.

## Публичные данные

Таблицы содержат только числа, идентификаторы случаев и ключи канона. В audio/traces оставлены события, тайминги/качество/исходы, убраны ASR words/heard, токены, гипотезы и последовательности распознанных хешей. Для повторного расчёта И-2 нужно локальное выполнение стенда, публичных агрегатов недостаточно.

`validated-runs.csv` содержит SHA полных приватных результатов для provenance. Они не совпадут с SHA редактированных публичных traces; последние покрыты MANIFEST.sha256. Манифест не является подписью разработчика или подтверждением качества выпуска.
