# Проверка каждого замечания 30.11

«Закрыто» ниже означает проверенный код и указанные тесты; не подменяет отсутствующую native приёмку. Формулировки PR использованы как заявления автора, а не как доказательства. Для каждого пункта проверен diff собственного приращения, затем взаимодействие на объединённом состоянии.

| Замечание | Итог | Проверка и оставшаяся работа |
|---|---|---|
| F24.1 | частично | Исходная гонка двух проверок исправлена, уникальный tmp есть. Поздний accept во время записи обходит барьер: N24.1. Новые параметры main: N24.2. |
| F27.1 | закрыто | После смерти worker остановка capture и отмена PCM подписки проходят исходную регрессию; повторный start возвращает ошибку. |
| F27.2 | закрыто | Поколение запроса отменяет поздний snippet после close/release, отсчёты обнуляются. Копия плеера — отдельное N34.4. |
| F28.1 | частично | Скалярные FK и атомарный отказ проверены. JSON-ссылки и согласованность владельцев не закрыты: N28.1. |
| F29.1 | закрыто | Черновик сохраняет видимый последний шаг, completed входит в транзакцию профиля; повтор после сбоя работает. |
| F29.2 | закрыто | Пустой план — nothingDue, фиктивного шага без диапазона нет. |
| F29.3 | код исправлен; native приёмка открыта | iOS channel и NSMicrophoneUsageDescription добавлены. Сборка/работа на iPhone не проверены. Q21 допустим для переводов системной строки, но не скрытого текста. |
| F29.4 | закрыто по коду и тестам | Импорт доступен из Start; UserDataChanges обновляет Today/Start/More и зависимые экраны. Полный device round-trip ещё нужен. |
| F29.5 | закрыто для erase | Внутренние user-data/diagnostics и временный импорт удаляются; исходный файловый тест проходит. Старые копии до erase — N33.5. |
| F33.1 | закрыто | Диапазон связывается с реальными units независимо от today step, включая полночь и Progress; 2,5 единицы дают две оценки и одну неполную попытку. |
| F33.2 | закрыто при первичной записи | Неполная попытка без rating. Но её повторный пересчёт после спора нарушает это правило: N34.2. |
| F33.3 | частично; блокер остаётся | Доставка того же результата идемпотентна, транзакция откатывается. Отдельное завершение Today не восстановимо после crash: N33.4/Q20. |
| F33.4 | частично | Новые записи без heardText, старое логическое поле очищается. Импорт сначала пишет приватные значения; физические копии не доказаны очищенными: N33.5. |
| F33.5 | частично | PositionUpdate больше не раскрывает слово; first-letter визуально исправлен. Семантика первой буквы/мусхафа раскрывает целое: N33.3. |
| F33.6 | частично; блокер остаётся | BACK/периодический checkpoint/восстановление частичной попытки добавлены. test теряет прочитанное, фон во время startup игнорируется: N33.1–2. Q19 не заменяет приёмку. |
| F33.7 | закрыто | Finish освобождается по SessionError, ошибке Stop и dispose; исходная регрессия проходит. |
| F34.1 | безопасно ограничено | iOS/macOS/Linux playback отключён до вызова BytesSource. Q18 можно отложить при сохранении ограничения; Android memory cleanup — N34.4. |
| F34.2 | частично | Молчание/notRead/unverified не проходят clean; corrected всё ещё проходит cleanWithoutHints: N34.1. |
| F34.3 | закрыто | Padding добавляет capture один раз; допустим доступный хвост, поздний неудачный fetch не уничтожает предыдущий фрагмент. |
| F34.4 | частично; блокер остаётся | Один простой спор снимает rating, storage.replace сохраняет null. История с неполным чтением, hardSpot и summary: N34.2–3/N36.1. |
| F35.1 | закрыто | Состояние saving предотвращает второй tap; репозиторий идемпотентен; ошибка оставляет возможность повторить. |
| F35.2 | закрыто | voice:false не читает повреждённые файлы модели. При локальном merge сохранены одновременно эта ветвь и QA5 snapshot. |
| F36.1 | частично; блокер остаётся | Ошибка создаёт hardSpot без кнопки упражнения, дубликат не создаётся; спор не снимает единственное основание: N36.1. |
| F36.2 | закрыто собственное приращение | ReadOutcome отличает voiceClean от selfRemembered/selfNotRemembered/left; fixedMode сохраняется. Источник voiceClean ещё неверен при corrected: N34.1. |
| F36.3 | частично; Q16 допустим | Переход только при omission первого слова; repetition/hesitation не частые hints. Входы по истории/середине и сравнение пары не завершены; не обещать их доступность. |
| F36.4 | закрыто | Результат показывается после успешной записи; retry пишет то же действие, без ложного закрепления. |
| F37.1 | закрыто собственное приращение | Стык/оба отрывка удерживаются после ошибки/left, курсор меняется после save; voiceClean зависит от N34.1. |
| F37.2 | закрыто | continuesLearning возвращает незаконченный шаг в /learn завтра, независимо от смены очереди FSRS; самопроверка остаётся отдельным методом. |
| F38.1 | закрыто | LessonEngine.resume восстанавливает stepIndex; смена contentVersion начинает новый урок. |
| F38.2 | исправлены маршруты; ограничение | Урок → lesson-next, skill → skill review с self-рейтингом и идемпотентностью. Это самооценка навыка, а не отсутствующая мини-проверка с контентом. Crash Today — N33.4. |
| F38.3 | закрыто | Ответ/курс переходят после записи; ошибка и left не засчитываются. Исходные тесты проходят. |
| F38.4 | частично | Плашка demo честна только визуально: реальные skill units всё равно создаются, N38.1. Q17 допустим после устранения этого противоречия. |
| F39.1 | закрыто собственное приращение | Progress reload и попытки реальной unit исправлены. Выбор маршрута Г — N48.1. |
| F39.2 | не закрыто | 14 дней и обещание «включено» остаются; Q15 допустим лишь с явным ограничением доступной функции или исправлением scheduler: N39.1. |
| F39.3 | закрыто по коду/тестам | Отказ scheduler и permissions виден, неудачная инициализация повторяется. Reboot/timezone/OEM проверять на устройстве. |
| F40.1 | закрыто; новый риск | При выключенной диагностике только share текста. Техническая причина с произвольным message нарушает allowlist: N29.1. |

## Сохранность старых регрессий

31 объявление тестов REVIEW/AUD (часть объявлений разворачивается в несколько случаев): тела и assertions совпадают после удаления пробелов, комментариев и необязательных запятых. Изменений ожиданий нет. Исходные тесты проходят в полном прогоне; единственное падение — существующий тест сверки config с обновлённым ТЗ. Результаты сравнения: `results/original-tests-comparison.json`. Добавленный в fake репозиторий допуск А нужен для тестирования разрешённой проверки и не меняет утверждений; реальный gate отдельно проверен красной регрессией N48.2.

## L10N и PR без прежнего номера F

249 новых ключей в каждом из en/kk/uz начинаются с `[Нужен перевод]`; параметры подстановки сохранены. ru остаётся источником. Это не готовые переводы для выпуска. №32: строгий режим/ошибки прототипа собственного нового блокера не показали; №41: main_dev открывает приложение, отдельный prototype entry сохранён. Оба можно сливать в рамках своего приращения. №42 фиксирует очередь, но запись блокера в очередь не разрешает выпуск проблемной функции.

## Аудит слушания: все AUD-01…14

| AUD | PR / QA | Итог |
|---|---|---|
| AUD-01 | 48 / QA7 | частично; gate и маршрут Г небезопасны: N48.1–2. Текущий корпус подтверждает только необходимость Г. |
| AUD-02 | 43 / QA1 | не закрыто полностью: повтор по новому времени теряется; ревизия не отменяет старое доказательство, N43.1–2. |
| AUD-03 | 44 + 33 / QA2–3 | повтор/запинка исключены из ошибок итога и цвета. Исходная регрессия проходит. Акустическая ошибка распознавания самого повтора не исчезает от этой правки. |
| AUD-04 | 43 / QA1 | CTC-время используется при корректных токенах. Unknown/fallback остаётся ложной точностью: N43.3. |
| AUD-05 | 47 / QA6 | нет наблюдений теперь unknown, но частичная обработка и отдельная сессия eval остаются: N47.1,3. |
| AUD-06 | 47 / QA6 | повторные события/открытия учитываются; взаимно однозначного сопоставления ещё нет: N47.2–3. |
| AUD-07 | 45 / QA4 | фактически отправленный PCM теперь соответствует границам. Это исправляет честность измерения, но не гарантирует тихий разрез: уже отправленное не отзывается. Сегментацию оценивать по новым замерам. |
| AUD-08 | QA9–QA10 / исследование | И-2 повторён на тех же edited cases: восстановление ожидаемого слова моделью не исчезло. Это не решается исправлением follow. |
| AUD-09 | 49 / QA8 | устаревшие partial не считаются, нагрузка измеряется. PCM/final очередь и реакция приложения не ограничены: N49.1. |
| AUD-10 | 46 / QA5 | model thresholds реально меняют factory, один снимок. Capture/ASR config и версии чистых попыток не подключены: N46.1–2. |
| AUD-11 | QA9–QA10 / исследование | Сходство написания по-прежнему служит уверенностью: одно отличие в слове длиной 7 даёт 0,857 > strongMatch 0,85. Отдельного исправления нет; порог открытия и доказательство правильности нужно разделить, не объявлять strongMatch=1 готовым решением без замера. |
| AUD-12 | 44 / QA2 | монотонные часы и gentle timer работают в тишине; детерминированная регрессия проходит. Стенд адаптирован к этим часам, live-clock контроль отдельно. |
| AUD-13 | 33 / QA3 | обычный скрытый текст и PositionUpdate исправлены; first-letter и mushaf semantics открыты: N33.3. |
| AUD-14 | 45 + 33 / QA4–3 | активность без VAD и индикатор отрезка улучшены. Нет гарантии обнаружения тихого чтения с первого кадра/после адаптации фона; нужно продолжение QA4. Не объявлять весь AUD закрытым. |

## Тесты, заявленные в таблицах PR

Ниже сохранены только имена/описания тестов, чтобы помощник мог сопоставить каждый пункт с исходным PR. Их фактический прогон — в журналах полного набора; новые красные проверки — в FINDINGS и отдельных логах.

- PR 24, F24.1: `REVIEW R24 concurrent accepts must not roll back a newer config`
- PR 24, F24.1: `two writes at once use their own temporary files`
- PR 27, F27.1: `REVIEW R27 worker death must release the microphone immediately`; `after the worker died, a new start is an error and leaves the microphone off`
- PR 27, F27.2: `REVIEW R27 an in-flight snippet must not survive closing review`
- PR 28, F28.1: `REVIEW R28 corrupted v1 relationships must be rejected atomically`; `an archive with a session of no profile / a unit under a parent that is not there / a word range out of order is refused and nothing is replaced`
- PR 29, F29.1: `REVIEW R29 failed onboarding leaves a resumable visible step`; `a start that failed at the end is finished by «Повторить»`
- PR 29, F29.2: `REVIEW R29 no due material must not create a step with no range`
- PR 29, F29.3: **Не проверено:** нет macOS и iPhone. Нужна проверка владельцем на iPhone: первый запуск, разрешение микрофона, экспорт и импорт. Перевод строки разрешения на kk/uz/en — в очереди (Q15+).
- PR 29, F29.4: `imported or erased data: «Сегодня» loads the stored plan again`
- PR 29, F29.5: `REVIEW R29 erase all removes the internal export copy`
- PR 33, AUD-13: `AUD-13: a position update alone must not expose text in recall/test`; `AUD-13: the reader reaching a hidden word neither shows it nor reads it out to a screen reader` (виджет, видимость и семантика)
- PR 33, AUD-03 (экран): `AUD-03 UI: a repetition must not repaint a correct word as error`
- PR 33, AUD-14 (экран): `AUD-14: «слышу» only while speech is picked out, not for a good level alone`
- PR 33, F33.1: `REVIEW R33 a reading crossing midnight still belongs to its unit`; `REVIEW R39 repeat from progress without Today step updates the unit`; `ПЛ-12: a reading of two and a half passages gives two attempts`
- PR 33, F33.2: `REVIEW R33 a partial hinted passage must not receive a rating`
- PR 33, F33.3: `REVIEW R33 replaying one result must not duplicate an attempt`; `REVIEW R33 passage transaction rolls back after a late write failure` (положительный контроль)
- PR 33, F33.4: `REVIEW R33 recognized text must not enter persistent storage` — в №34 (ему нужен `RecordedReading`); здесь `a confirmed mistake is stored, but not what was heard`; `review F33.4: heard text stored by an older version is removed`
- PR 33, F33.5: `REVIEW R33 position tracking must not reveal a word in test mode`; `REVIEW R33 first-letter hint must not reveal the whole word`; `a first-letter hint is listed until the word opens`
- PR 33, F33.6: `a pause keeps the reading so far; «Закончить» drops the copy`; `ЭЧ-07: a reading the app was closed in is written at the next start, once, without a rating for the unread part`; `a damaged reading checkpoint is dropped`
- PR 33, F33.7: `REVIEW R33 finishing settles when the session worker fails`; `a Stop that fails ends «Закончить» with the error`
- PR 34, F34.1: `review F34.1: where playing would write a file, «Послушать себя» is off`
- PR 34, F34.2: `REVIEW R34 no speech must not pass the learning or exercise check`
- PR 34, F34.3: `audio_pipeline_test: a snippet whose padding is not recorded yet takes what there is`
- PR 34, F34.4: `REVIEW R34 disputing a mistake must remove its FSRS rating`; `storage: replacing an attempt keeps a rating taken away`
- PR 34, F33.4 (тест здесь): `REVIEW R33 recognized text must not enter persistent storage`
- PR 35, F35.1: `REVIEW R35 rapid answer taps must save only once`; `review F35.1: the same self-check written twice counts once`; `a failed write keeps the answer step for another try`
- PR 35, F35.2: `review F35.2: damaged model files do not stop a self-check`
- PR 36, F36.1: `REVIEW R36 a confirmed error creates a hard spot before exercise`
- PR 36, F36.2: `REVIEW R36 downloading a model must preserve an exercise fixed mode`; `self-check: the screen hides the text until «Готово»` (проверяет результат `selfNotRemembered`)
- PR 36, F36.3: `review F36.3: only a skipped first word of an ayah is a missed start; a repetition is read again`
- PR 36, F36.4: `review F36.4: a failed write shows no result and can be retried`
- PR 37, F37.1: `REVIEW R37 failed junction check must not finish learning`; `review F37.1: a failed save keeps the step where it was`; в `ЗН-01, ЗН-03 … progress is kept (ЗН-04)` — курсор по виду шага
- PR 37, F37.2: `review F37.2: a learning that stopped midway goes on in «Заучивание» also as a review step`; в репозитории — `continuesLearning` после сохранённого шага
- PR 38, F38.1: `REVIEW R38 reopening a lesson resumes the saved step`
- PR 38, F38.2: `review F38.2: a lesson step opens the next lesson, a skill step its review`; `review F38.2: a skill review rates the skill unit once`
- PR 38, F38.3: `review F38.3: a failed write keeps the step to answer again`
- PR 38, F38.4: `the course screen shows stages, the paid badge and Continue` (проверяет пометку)
- PR 39, F39.1: `REVIEW R39 repeat from progress without Today step updates the unit` (из №33); `review F39.1: imported or erased data reloads the map`
- PR 39, F39.2: —
- PR 39, F39.3: `review F39.3: reminders the phone refused are reported, then cleared once it takes them`; `review F39.3: refused reminders are shown, and a refused question counts as not allowed`
- PR 40, F40.1: `with diagnostics the file goes; without, only the text and no file (review F40.1)`
- PR 43, AUD-02: `AUD-02: a final correction must not silently lose a heard word`; `QA1: … replacement at the start of a partial / a deleted word is not taken twice / an inserted word at the start is taken / the same word read again is a new word`
- PR 43, AUD-04: `AUD-04: alignment must retain distinct acoustic times within a segment`; `QA1: word times come from the tokens; without them none is guessed`
- PR 44, AUD-03 (session): `AUD-03: an exact repetition is not an error in the session result`
- PR 44, AUD-12: `QA2 / AUD-12: in gentle mode the self-correction window closes in silence too, by the session clock` — детерминированный, без `sleep`: таймер вызывается вручную. Без тика тест падает, с ним проходит.
- PR 45, AUD-07: `QA4 / AUD-07: on continuous speech longer than 15 s each closed segment is exactly the audio decoded for it…` — 40 с речи без пауз. Для каждого отрезка проверяется: границы = отправленные диапазоны, звук совпадает по отсчётам, следующий отрезок начинается с конца предыдущего, длина ограничена. На старом коде граница закрытия (14 760) не совпадала с распознанным звуком (14 960).
- PR 45, AUD-14: Группа `QA4 / AUD-14` в `signal_quality_estimator_test.dart`, 4 теста: активность без речи → `tooQuiet` с верным началом; ровный фон 12 с → `ok`; выключенный микрофон в начале → не фон; речь, услышанная VAD, обрывает отрезок активности.
- PR 46, AUD-10: `session_params_snapshot_test.dart` — **настоящая** factory (подменён только распознаватель): `confirmContextWords: 30` меняет итог пропущенного слова (было «ошибка»); `maxSkip: 0` меняет следование (меньше открытых слов); в событиях хеш ровно того файла; сломанные файлы (`[]`, неверный тип, не JSON) → `invalidThresholds`.
- PR 47, AUD-05: Тест Астры `AUD-05: no observed words and no decisions are not zero refusals`; `QA6 / AUD-05: an empty recognition file fails the run`; `QA6 / AUD-05: a segment cut off before its final fails the run`; `refusals have a value once something was observed`.
- PR 47, AUD-06: Тест Астры `AUD-06: one annotated omission cannot generate two true positives`; `a repeated alarm is counted apart, not as a false alarm`; `one annotated insertion is found by one event only`; `openings are a sequence: a word opened again is visible`.
- PR 48, AUD-01: `release_gate_test.dart`: `eval.json` прототипа → Г; оценка этих правил → её режим; оценка других правил или сломанный файл → Г; **«QA7 / AUD-01: a prototype package announces no mistakes»** — подтверждённый пропуск не красит слово, нет в «Разборе», в записи попытки `checks` пустые, слово `unverified`, ошибок в итоге 0; «visible text only, no strict behavior» — режим и строгость нельзя включить, сессия стартует `supported`/`gentle`; dev — всё включается и ошибка видна. Виджет-тесты: в Г нет выбора режима и строгого переключателя, есть честный текст; в dev видна пометка эксперимента.
- PR 49, AUD-09: `recognition_load_test.dart` проигрывает **настоящее расписание**: кадры по 40 мс, отрезки по 15 с (вынужденные разрезы сплошного чтения), partial каждые 500 мс с окном до 8 с, final на весь отрезок, 60 с чтения на виртуальных часах. Решение о пропуске — та же функция, что в рабочем изоляте. Проверено: модель с RTF куска 0,1 **без пропуска отстаёт** (совокупный RTF > 1, ожидание > 8 с); **с пропуском успевает** (RTF ≤ 1, ожидание и p95 в пределах, все 4 final на месте); телефон медленнее речи → `tooSlow`; быстрый телефон ничего не пропускает.
