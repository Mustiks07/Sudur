# Начать здесь

1. REPORT.ru.md — итог и границы проверки.
2. CODE-VERDICTS.md — все точные SHA и порядок слияния.
3. CLOSURE-MATRIX.md — каждое N из 01.12, тест/статус.
4. FINDINGS.md и TASKS.md — 11 дефектов и задания Opus.
5. ADR-REVIEW.md — решения по трём ADR простыми словами.
6. AUDIO-REPORT.md — реальные числа; audio/results — детализация по каждому случаю.
7. REPRODUCE.md — воспроизведение; patches/regressions.patch — десять новых красных тестов.

MANIFEST.sha256 покрывает все файлы, кроме самого манифеста. Проверка: `sha256sum -c MANIFEST.sha256` из этой папки. SHA256 всего ZIP лежит рядом с ZIP. PACKAGE-CHECK.txt фиксирует проверку состава. Не добавляйте к этому архиву локальные private-аудио, модели и полные ASR-трассы.
