# Закрытие замечаний 01.12

54 прежние регрессионные декларации (30.11 + 01.12 + аудио) найдены и сравнены лексически: проверяемые тела и утверждения не ослаблены. Один тест QA7 перенесён в release_gate_test.dart. Форматирование и запятые не считались изменением смысла; подтверждение — results/original-tests-comparison.json. В штатном полном прогоне все эти тесты проходят. PASS старого теста не означает полноты исправления: новые граничные случаи приведены отдельно.

| Замечание | Закрыто? | Доказательство / предел |
|---|---|---|
| N24.1 | Нет, частично | Обе старые R24 проходят, но DEC02 R24 failed compensation — FAIL. T24.1. |
| N24.2 | Да | content: built-in values match docs/tz 12.4; activityAboveFloorDb/noiseFloorWindowMs присутствуют в схеме и AudioConfig. Штатный content suite PASS. |
| N28.1 | Да | DEC01 R28 archive cannot contain orphan error event ids — PASS; self-parent/cycle regression — PASS. Проверены error_event_ids, принадлежность событий сессии и согласованность profile у unit/session/parent до транзакции импорта. |
| N29.1 | Да | DEC01 R40 unknown exception does not export arbitrary payload — PASS; failure_reason_test / repository diagnostics — PASS. Произвольное сообщение исключения не сериализуется; разрешённые детали формируются отдельно. |
| N33.1 | Да для заявленного восстановления | DEC01 R33 checkpoint preserves heard word in test и recall — PASS; Q19 VM/repository tests — PASS. _heard отделён от оформления; реальная сессия передаёт checkpoint через диагностический порт. Не доказано телефонным kill-process; см. TASKS. |
| N33.2 | Да для фонового старта | DEC01 R33 background during microphone startup stays paused — PASS. Pending pause применяется после завершения Start. Остальные причины pause требуют ADR0007; это не объявляется закрытым этим тестом. |
| N33.3 | Да | DEC01 QA3 first-letter hint does not speak the whole word; N33.3 first-letter semantics; hidden mushaf semantics — PASS. В первой букве доступен только показанный grapheme; в скрытом аяте нет полного canonicalText. |
| N33.4 | Да | N33.4 / Q20: the step closes with its reading — repository tests PASS: транзакция, повтор результата, день начала при переходе через полночь. finish(partial:true) не завершает Today. |
| N33.5 | Нет, частично | Файловая регрессия N33.5 про импорт/журнал — PASS; DEC02 R33 upgrade clears legacy private export — FAIL. Новый импорт очищен до SQLite, старые внутренние выгрузки при обновлении не очищаются. T33.1. |
| N34.1 | Да для самоисправления | DEC01 R34 self correction cannot pass a clean learning check — PASS. corrected не проходит clean/cleanWithoutHints. Отдельный недостаток режима Г — T48.2. |
| N34.2 | Да | DEC01 R34 dispute rebuild respects unrated partial: true и false — PASS; originally familiar queue — PASS. Неоценённые попытки не воспроизводятся как штраф; хранимые ratings синхронизируются с пересчётом. |
| N34.3 | Да | DEC01 R34 disputed mistake disappears from summary errors — PASS. Summary использует актуальный набор disputed/confirmed, включая случай другой оставшейся подтверждённой ошибки. |
| N34.4 | Да для Android | device_service_test N34.4 release drops the player; stop only stops it — PASS. releasePlayback убирает ссылку и вызывает release/dispose. Нативный отказ/прерывание на устройстве отдельно; iOS относится к №51. |
| N36.1 | Да для снятия спорной ошибки | DEC01 R36 disputed sole error leaves no active hard spot и N36.1 mistake coming again — PASS. Новый смежный дефект повторного открытия места после тренировки: T36.1, DEC02 R36 — FAIL. |
| N38.1 | Да | DEC01 R38 demo lessons must not feed real skill planning — PASS. SkillsLearned из пакета с тестовой contentVersion не создаёт настоящих skill units. |
| N39.1 | Да, честное ограничение | N39.1: reminders say how far ahead they are scheduled — PASS. ARB remindersValidFor показывает reminderDaysAhead; срок 14 дней остаётся ограничением, Q15 не выполнен этим PR. |
| N43.1 | Нет, частично | DEC01 QA1 repeated word in a new acoustic window is new — PASS; DEC02 R43 late-recognized repetition in overlapping audio — FAIL. T43.1. |
| N43.2 | Нет, отложено в ADR0008 | Протокол отзыва не добавлен; _revise добавляет новые слова без отзыва прежних доказательств. Допустимость отсрочки только при честном режиме Г, после T48.2. Это не закрыто зелёным LCS-тестом. |
| N43.3 | Нет, отложено в ADR0008 | HeardWord.atMs по-прежнему обязательный, follower подставляет конец результата. Передача доступных CTC-времён проверена исходным AUD-04; неизвестность времени не исправлена. |
| N46.1 | Нет, частично | Factory mapping tests PASS; реальный repository всё ещё использует default parameters. T46.1. Один снимок thresholds есть, подключение подписанного config отсутствует. |
| N46.2 | Да для передачи имеющихся версий | DEC01 QA5 clean reading retains the actual rules version — PASS; SessionStarted → VM → ReadingResult/checkpoint → attempt прослежен. Полнота самого идентификатора не обеспечена: T46.2, DEC02 R46 — FAIL. |
| N47.1 | Да в границах v1 | DEC01 QA6 partial coverage is not zero refusals — PASS; Counts добавляет ненаблюдённые произнесённые слова отдельно по записи. Полноценные отказы настоящей сессии/вхождения — всё ещё N47.3. |
| N47.2 | Да в границах v1 | DEC01 QA6 one detection must not consume two gold errors — PASS; максимальное двудольное сопоставление заменяет жадное поглощение нескольких gold за один TP. Корпус v1 остаётся по ключам, не по вхождениям. |
| N47.3 | Нет; машинный запрет подтверждён, человеческая маркировка неполна | JSON notReleaseEvidence=true; реальный сгенерированный JSON → releaseModeOf даёт Г (producer-consumer.log). Штатный тест помеченного отчёта PASS. Markdown/CLI без предупреждения: T47.1, DEC02 R47 — FAIL. Replay через ReadingSession и корпус v2 отсутствуют, как и заявлено. |
| N48.1 | Да для маршрутов; осторожный результат частичен | Router/release_gate tests PASS: Today и прямой /read без mode=supported отправляются в /self до показа текста. Чтение по видимому тексту rated=false. Автоматическое clean/checkpoint расходятся с этим: T48.2. |
| N48.2 | Нет, частично | Исходная DEC01 QA7 empty groups PASS (перенесена без ослабления); missing eval закрывает gate; точный thresholds hash проверяется. Подмножество групп даёт А, полный runtime config не привязан: T48.1, T46.2. |
| N49.1 | Нет, частично | Реальная очередь ограничена до SendPort, N49.1 tests PASS. DEC02 R49 real factory stops capture and exposes queue overload — FAIL. ADR0006 ещё не реализован; T49.1. |
| N49.2 | Да | recognition_load использует meta; новый хостовый стенд запускается обычным dart run без foundation→meta shim. Native ASR test PASS, все полные pipeline-серии компилируются. |

Q19/Q20 входят в точную голову №33. Тесты проверяют продолжение с сохранённого слова и атомарное завершение шага. Отсрочка этих двух задач больше не заявляется. Полный набор причин паузы по-прежнему ждёт ADR0007; Q18 отдельно оценивается в №51.
