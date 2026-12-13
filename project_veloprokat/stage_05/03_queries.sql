-- =====================================================================
-- 03_queries.sql — каталог запросов: задачи из ТЗ (этап 1).
-- Время в запросах — now() / CURRENT_DATE; результаты в отчёте
-- получены 13.12.2026.
-- =====================================================================

-- Задача 1 (П1, процесс «Поиск доступных велосипедов»).
-- Доступные к выдаче велосипеды на станции: статус «доступен» и
-- состояние «исправен» (правило Б5), с номером стойки.
-- Приёмы: фильтрация, сортировка; идёт по индексу (station, status).
SELECT b.rack_number   AS стойка,
       b.serial_number AS велосипед,
       b.model         AS модель
FROM bicycle b
WHERE b.station   = 'Центральная'
  AND b.status    = 'доступен'
  AND b.condition = 'исправен'
ORDER BY b.rack_number, b.serial_number;

-- Задача 2 (экран оператора). Сводка по всем станциям: сколько
-- велосипедов в каждом статусе и заполненность станции.
-- Приёмы: LEFT JOIN (станция без велосипедов не пропадает),
-- COUNT ... FILTER, арифметика, ROUND.
SELECT s.name                                                AS станция,
       s.capacity                                            AS вместимость,
       COUNT(b.serial_number) FILTER (WHERE b.status = 'доступен')  AS доступно,
       COUNT(b.serial_number) FILTER (WHERE b.status = 'выдан')     AS выдано,
       COUNT(b.serial_number) FILTER (WHERE b.status = 'в ремонте') AS в_ремонте,
       ROUND(100.0 * COUNT(b.serial_number) FILTER (WHERE b.status <> 'списан')
             / s.capacity, 1)                                AS заполненность_проц
FROM station s
LEFT JOIN bicycle b ON b.station = s.name
GROUP BY s.name, s.capacity
ORDER BY s.name;

-- Задача 3 (П3 + Б1, Б2, Б5 — процесс «Выдача велосипеда»).
-- Перед выдачей: можно ли выдать велосипед WTU100005 клиенту К-000003?
-- Одним запросом проверяются все условия; приёмы: CASE, EXISTS / NOT EXISTS.
SELECT b.serial_number AS велосипед,
       CASE
           WHEN b.status <> 'доступен'      THEN 'нельзя: статус «' || b.status || '»'
           WHEN b.condition <> 'исправен'   THEN 'нельзя: состояние «' || b.condition || '» (Б5)'
           WHEN EXISTS (SELECT 1 FROM trip t
                        WHERE t.bicycle = b.serial_number AND t.end_time IS NULL)
                                            THEN 'нельзя: велосипед в поездке (Б1)'
           WHEN EXISTS (SELECT 1 FROM trip t
                        WHERE t.client = 'К-000003' AND t.end_time IS NULL)
                                            THEN 'нельзя: у клиента есть активная поездка (Б2)'
           ELSE 'можно выдавать'
       END AS решение
FROM bicycle b
WHERE b.serial_number IN ('WTU100005', 'WTU100004', 'WTU100002', 'WTU100008');

-- Задача 4 (П5, процесс «Просмотр своих поездок»).
-- Поездки клиента К-000001: новые сверху, длительность и статус.
-- Приёмы: CASE, COALESCE, арифметика дат; идёт по индексу (client, start_time DESC).
SELECT t.trip_id                                      AS поездка,
       t.start_time::date                             AS дата,
       t.bicycle                                      AS велосипед,
       CASE WHEN t.end_time IS NULL THEN 'активна' ELSE 'завершена' END AS статус,
       ROUND(EXTRACT(EPOCH FROM COALESCE(t.end_time, now()) - t.start_time) / 60) AS минут,
       COALESCE(t.fine::text, '—')                    AS штраф
FROM trip t
WHERE t.client = 'К-000001'
ORDER BY t.start_time DESC;

-- Задача 5 (роль «Клиент» → «Просмотр штрафов»; процесс «Начисление штрафов»).
-- Клиенты со штрафами: число поездок со штрафом и сумма.
-- Приёмы: JOIN 2 таблиц, GROUP BY + HAVING, SUM.
SELECT c.client_number                    AS клиент,
       c.last_name || ' ' || c.first_name AS фио,
       COUNT(t.fine)                      AS поездок_со_штрафом,
       SUM(t.fine)                        AS сумма_штрафов
FROM client c
JOIN trip t ON t.client = c.client_number
GROUP BY c.client_number, c.last_name, c.first_name
HAVING SUM(t.fine) > 0
ORDER BY сумма_штрафов DESC;

-- Задача 6 (П4, «Отчёт по загрузке станций»).
-- Загрузка станций за период 01.12–13.12.2026: поездки, клиенты,
-- средняя длительность, штрафы. Станция поездки — станция оператора,
-- оформившего выдачу. Приёмы: JOIN 3 таблиц, LEFT JOIN с фильтром в ON,
-- COUNT, AVG, SUM; идёт по индексу trip(start_time).
SELECT s.name                                        AS станция,
       COUNT(t.trip_id)                              AS поездок,
       COUNT(DISTINCT t.client)                      AS клиентов,
       ROUND(AVG(EXTRACT(EPOCH FROM t.end_time - t.start_time) / 60)) AS средняя_длит_мин,
       COALESCE(SUM(t.fine), 0)                      AS штрафы
FROM station s
LEFT JOIN employee e ON e.station = s.name
LEFT JOIN trip t     ON t.employee = e.employee_number
                    AND t.start_time >= '2026-12-01' AND t.start_time < '2026-12-14'
GROUP BY s.name
ORDER BY поездок DESC, станция;

-- Задача 7 (процесс «Отчёт по инцидентам»).
-- Инциденты за декабрь: велосипед, кто зафиксировал, стоимость;
-- в конце — итог. Приёмы: JOIN 3 таблиц, UNION ALL (строка итога), COALESCE.
SELECT i.incident_date::text                AS дата,
       i.bicycle                            AS велосипед,
       b.status                             AS статус_сейчас,
       e.last_name                          AS зафиксировал,
       COALESCE(i.repair_cost::text, 'не оценена') AS стоимость
FROM incident i
JOIN bicycle  b ON b.serial_number   = i.bicycle
JOIN employee e ON e.employee_number = i.employee
WHERE i.incident_date >= '2026-12-01'
UNION ALL
SELECT 'ИТОГО', COUNT(*)::text || ' инцид.', '', '', SUM(repair_cost)::text || ' (оценённые)'
FROM incident
WHERE incident_date >= '2026-12-01'
ORDER BY 1;

-- Задача 8 (история велосипеда для механика).
-- Единая лента событий велосипеда WTU100008: поездки и инциденты.
-- Приёмы: UNION ALL двух разных таблиц, сортировка общей ленты.
SELECT t.start_time::date AS дата, 'поездка'  AS событие,
       'клиент ' || t.client || COALESCE(', штраф ' || t.fine, '') AS подробности
FROM trip t WHERE t.bicycle = 'WTU100008'
UNION ALL
SELECT i.incident_date, 'инцидент', i.description
FROM incident i WHERE i.bicycle = 'WTU100008'
ORDER BY дата;

-- Задача 9 (контроль абонементов, правило Б3).
-- Действующие абонементы, которые истекают в ближайшие 7 дней, и
-- сколько продлений ещё доступно (Б7). Приёмы: JOIN, арифметика дат, CASE.
SELECT c.last_name || ' ' || c.first_name AS клиент,
       s.tariff                           AS тариф,
       s.end_date                         AS окончание,
       s.end_date - CURRENT_DATE          AS осталось_дней,
       CASE WHEN s.renewal_count < 2 THEN 'можно продлить (' || (2 - s.renewal_count) || ')'
            ELSE 'лимит продлений исчерпан' END AS продление
FROM subscription s
JOIN client c ON c.client_number = s.client
WHERE s.end_date BETWEEN CURRENT_DATE AND CURRENT_DATE + 7
ORDER BY s.end_date;

-- Задача 10 (маркетинг). Абонентские клиенты без действующего абонемента
-- и клиенты, которые ни разу не ездили.
-- Приёмы: NOT EXISTS (корректно при NULL, в отличие от NOT IN), UNION.
SELECT c.client_number AS клиент, c.last_name AS фамилия, 'абонентский без действующего абонемента' AS причина
FROM client c
WHERE c.client_type = 'абонентский'
  AND NOT EXISTS (SELECT 1 FROM subscription s
                  WHERE s.client = c.client_number AND s.end_date >= CURRENT_DATE)
UNION
SELECT c.client_number, c.last_name, 'ни одной поездки'
FROM client c
WHERE NOT EXISTS (SELECT 1 FROM trip t WHERE t.client = c.client_number)
ORDER BY клиент;

-- Задача 11 (отчёт администратора). Топ-5 велосипедов по числу поездок
-- и место каждого внутри своей станции.
-- Приёмы: CTE, LEFT JOIN, оконная функция RANK() OVER (PARTITION BY), LIMIT.
WITH usage AS (
    SELECT b.serial_number, b.station, b.status, COUNT(t.trip_id) AS trips
    FROM bicycle b
    LEFT JOIN trip t ON t.bicycle = b.serial_number
    GROUP BY b.serial_number, b.station, b.status
)
SELECT serial_number AS велосипед,
       station       AS станция,
       status        AS статус,
       trips         AS поездок,
       RANK() OVER (PARTITION BY station ORDER BY trips DESC) AS место_на_станции
FROM usage
ORDER BY trips DESC, serial_number
LIMIT 5;

-- Задача 12 (отчёт администратора). Операторы, у которых выдач больше
-- среднего по операторам. Приёмы: подзапрос в FROM (derived table),
-- скалярный подзапрос в WHERE.
SELECT o.оператор, o.станция, o.выдач
FROM (SELECT e.last_name AS оператор, e.station AS станция, COUNT(t.trip_id) AS выдач
      FROM employee e
      LEFT JOIN trip t ON t.employee = e.employee_number
      WHERE e.position = 'оператор'
      GROUP BY e.employee_number, e.last_name, e.station) o
WHERE o.выдач > (SELECT AVG(cnt) FROM (SELECT COUNT(t.trip_id) AS cnt
                                       FROM employee e
                                       LEFT JOIN trip t ON t.employee = e.employee_number
                                       WHERE e.position = 'оператор'
                                       GROUP BY e.employee_number) a)
ORDER BY o.выдач DESC;

-- Задача 13. Отчётные представления (VIEW) — как их читает приложение:
-- приложение накладывает свой WHERE поверх VIEW.
SELECT * FROM v_available_bicycles WHERE "Станция" = 'Набережная';
SELECT * FROM v_active_trips ORDER BY "Начало";
SELECT * FROM v_operator_stats ORDER BY "Выдач всего" DESC;
SELECT * FROM v_station_load_by_day WHERE "Дата" >= '2026-12-10' ORDER BY "Дата", "Станция";
SELECT * FROM v_incident_report ORDER BY "Дата";
