-- =====================================================================
-- 06_export.sql — выгрузка отчётов в CSV для Excel (psql, \copy).
-- Запуск из папки stage_05: psql -d velo -f 06_export.sql
-- Разделитель «;» — стандарт для русской локали Excel (запятая там —
-- десятичный разделитель). Кодировка UTF-8, первая строка — заголовки,
-- их дают русские псевдонимы колонок VIEW.
-- В pgAdmin то же самое: выполнить SELECT * FROM <view> → «Save results to file».
-- =====================================================================

\copy (SELECT * FROM v_station_load_by_day ORDER BY "Дата", "Станция") TO 'export/station_load_by_day.csv' WITH (FORMAT csv, HEADER true, DELIMITER ';', ENCODING 'UTF8')
\copy (SELECT * FROM v_operator_stats ORDER BY "Выдач всего" DESC) TO 'export/operator_stats.csv' WITH (FORMAT csv, HEADER true, DELIMITER ';', ENCODING 'UTF8')
\copy (SELECT * FROM v_incident_report ORDER BY "Дата") TO 'export/incident_report.csv' WITH (FORMAT csv, HEADER true, DELIMITER ';', ENCODING 'UTF8')
