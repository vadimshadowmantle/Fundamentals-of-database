-- =====================================================================
-- 04_dml.sql — изменение данных: процессы этапа 1 в транзакциях.
-- Правила: перед каждым UPDATE/DELETE — контрольный SELECT с тем же
-- WHERE; взаимозависимые операции — в одной транзакции (BEGIN … COMMIT).
-- =====================================================================

-- ---------------------------------------------------------------------
-- Процесс «Выдача велосипеда»: К-000003 берёт WTU100005 у оператора Т-0001.
-- Поездка и статус велосипеда меняются вместе — или не меняются вовсе.
-- ---------------------------------------------------------------------
BEGIN;
-- контрольный SELECT + блокировка строки велосипеда: пока транзакция идёт,
-- второй оператор не сможет выдать тот же велосипед
SELECT serial_number, status, condition
FROM bicycle
WHERE serial_number = 'WTU100005'
FOR UPDATE;
-- Б5 (логика приложения): статус меняется, только если велосипед «доступен» и
-- «исправен»; поездка создаётся только из строки, которую UPDATE реально изменил.
-- Если условие не выполнено, UPDATE вернёт 0 строк и поездка не появится.
-- Б1 и Б2 дополнительно гарантируют частичные UNIQUE-индексы.
WITH issued AS (
    UPDATE bicycle SET status = 'выдан'
    WHERE serial_number = 'WTU100005' AND status = 'доступен' AND condition = 'исправен'
    RETURNING serial_number
)
INSERT INTO trip (client, bicycle, employee)
SELECT 'К-000003', serial_number, 'Т-0001' FROM issued
RETURNING trip_id, client, bicycle, start_time::date AS дата;
-- контроль: велосипед теперь «выдан»
SELECT serial_number, status FROM bicycle WHERE serial_number = 'WTU100005';
COMMIT;

-- Та же операция для повреждённого велосипеда (Б5): WTU100004 «требует осмотра» —
-- UPDATE не находит строку, поездка не создаётся (INSERT 0 0).
BEGIN;
WITH issued AS (
    UPDATE bicycle SET status = 'выдан'
    WHERE serial_number = 'WTU100004' AND status = 'доступен' AND condition = 'исправен'
    RETURNING serial_number
)
INSERT INTO trip (client, bicycle, employee)
SELECT 'К-000005', serial_number, 'Т-0001' FROM issued
RETURNING trip_id;
COMMIT;

-- ---------------------------------------------------------------------
-- Процесс «Возврат велосипеда» с повреждением: К-000004 возвращает WTU100002
-- на Набережную, стойка 1. Оператор фиксирует повреждение и штраф.
-- ---------------------------------------------------------------------
BEGIN;
-- контрольный SELECT: какую поездку закрываем
SELECT trip_id, client, bicycle, start_time FROM trip
WHERE bicycle = 'WTU100002' AND end_time IS NULL;
UPDATE trip SET end_time = now(), fine = 800.00
WHERE bicycle = 'WTU100002' AND end_time IS NULL
RETURNING trip_id, end_time IS NOT NULL AS закрыта, fine;
INSERT INTO incident (bicycle, employee, description, repair_cost)
VALUES ('WTU100002', 'Т-0004', 'Сломан замок седла при возврате', NULL)
RETURNING incident_id, bicycle, incident_date;
UPDATE bicycle
SET status = 'в ремонте', condition = 'повреждён', station = 'Набережная', rack_number = 1
WHERE serial_number = 'WTU100002'
RETURNING serial_number, status, condition, station, rack_number;
COMMIT;

-- ---------------------------------------------------------------------
-- Процесс «Ремонт велосипеда»: WTU100013 отремонтирован.
-- Обновление из другой таблицы не нужно — меняем одну строку.
-- ---------------------------------------------------------------------
SELECT serial_number, status, condition FROM bicycle WHERE serial_number = 'WTU100013';
UPDATE bicycle SET status = 'доступен', condition = 'исправен'
WHERE serial_number = 'WTU100013'
RETURNING serial_number, status, condition;

-- ---------------------------------------------------------------------
-- Продление абонемента К-000007 (Б7: не более 2 продлений).
-- Новая дата окончания = старая + срок тарифа: UPDATE … FROM другой таблицы.
-- ---------------------------------------------------------------------
SELECT s.subscription_number, s.end_date, s.renewal_count, t.duration_days
FROM subscription s JOIN tariff t ON t.name = s.tariff
WHERE s.client = 'К-000007' AND s.end_date >= CURRENT_DATE;
UPDATE subscription s
SET end_date = s.end_date + t.duration_days,
    renewal_count = s.renewal_count + 1
FROM tariff t
WHERE t.name = s.tariff
  AND s.client = 'К-000007' AND s.end_date >= CURRENT_DATE
RETURNING s.subscription_number, s.end_date, s.renewal_count;

-- ---------------------------------------------------------------------
-- Процесс «Перемещение велосипеда»: WTU100015 с Центральной на Вокзальную.
-- Составной FK (станция, стойка) не даст поставить велосипед в стойку,
-- которой нет на станции назначения.
-- ---------------------------------------------------------------------
SELECT serial_number, station, rack_number, status FROM bicycle WHERE serial_number = 'WTU100015';
UPDATE bicycle SET station = 'Вокзальная', rack_number = 1
WHERE serial_number = 'WTU100015' AND status = 'доступен'
RETURNING serial_number, station, rack_number;

-- ---------------------------------------------------------------------
-- Удаление: клиент К-000012 зарегистрирован по ошибке.
-- Контрольный SELECT показывает, что истории нет; телефоны удалятся
-- каскадно, а клиента с поездками или абонементами удалить нельзя (RESTRICT).
-- ---------------------------------------------------------------------
SELECT c.client_number,
       (SELECT COUNT(*) FROM trip t WHERE t.client = c.client_number)         AS поездок,
       (SELECT COUNT(*) FROM subscription s WHERE s.client = c.client_number) AS абонементов
FROM client c WHERE c.client_number = 'К-000012';
DELETE FROM client WHERE client_number = 'К-000012'
RETURNING client_number, last_name;
