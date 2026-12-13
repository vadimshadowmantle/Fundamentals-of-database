-- =====================================================================
-- 05_constraint_checks.sql — проверка ограничений.
-- Каждая команда нарушает одно ограничение и ДОЛЖНА завершиться ошибкой.
-- Запуск: psql -v ON_ERROR_STOP=0 -f 05_constraint_checks.sql
-- (скрипт продолжает работу после каждой ошибки). Данные не меняются.
-- =====================================================================

-- 1. PK: повтор серийного номера велосипеда (Б8)
INSERT INTO bicycle VALUES ('WTU100001', 'Stels', 'исправен', 'доступен', 'Центральная', 1);

-- 2. PK: повтор номера клиента (Б9)
INSERT INTO client VALUES ('К-000001', 'Дубль', 'Клиент', NULL, '1990-01-01', 'разовый', '2026-12-13');

-- 3. PK: повтор табельного номера (Б11)
INSERT INTO employee VALUES ('Т-0001', 'Дубль', 'Сотрудник', NULL, 'администратор', NULL);

-- 4. PK справочника значений: повтор статуса
INSERT INTO bicycle_status VALUES ('доступен', 'дубль');

-- 5. FK: поездка несуществующего клиента
INSERT INTO trip (client, bicycle, employee) VALUES ('К-999999', 'WTU100001', 'Т-0001');

-- 6. FK на справочник значений: тип клиента, которого нет
INSERT INTO client VALUES ('К-000099', 'Тест', 'Тест', NULL, '1990-01-01', 'корпоративный', '2026-12-13');

-- 7. Составной FK: стойка 5 на Набережной не существует
INSERT INTO bicycle VALUES ('WTU199999', 'Stels', 'исправен', 'доступен', 'Набережная', 5);

-- 8. UNIQUE (частичный, Б1): велосипед WTU100007 уже в активной поездке
INSERT INTO trip (client, bicycle, employee) VALUES ('К-000001', 'WTU100007', 'Т-0003');

-- 9. UNIQUE (частичный, Б2): у клиента К-000007 уже есть активная поездка
INSERT INTO trip (client, bicycle, employee) VALUES ('К-000007', 'WTU100001', 'Т-0001');

-- 10. UNIQUE (PK телефона): номер уже принадлежит другому клиенту
INSERT INTO phone VALUES ('+7 (911) 111-22-33', 'К-000002');

-- 11. CHECK chk_station_capacity: вместимость 0
INSERT INTO station VALUES ('Тестовая', 'ул. Тестовая, 1', 0);

-- 12. CHECK chk_rack_number: номер стойки 0
INSERT INTO rack VALUES ('Вокзальная', 0, 5);

-- 13. CHECK chk_rack_capacity: отрицательная вместимость стойки
INSERT INTO rack VALUES ('Вокзальная', 2, -1);

-- 14. CHECK chk_tariff_price: отрицательная цена
INSERT INTO tariff VALUES ('Скидочный', -10.00, 30);

-- 15. CHECK chk_tariff_duration (Б3): срок 400 дней
INSERT INTO tariff VALUES ('Вечный', 9990.00, 400);

-- 16. CHECK chk_client_birth_before_registration: дата рождения позже регистрации
INSERT INTO client VALUES ('К-000098', 'Тест', 'Тест', NULL, '2030-01-01', 'разовый', '2026-12-13');

-- 17. CHECK chk_operator_has_station (Б10): оператор без станции
INSERT INTO employee VALUES ('Т-0099', 'Тест', 'Тест', NULL, 'оператор', NULL);

-- 18. CHECK chk_subscription_renewals (Б7): третье продление
UPDATE subscription SET renewal_count = 3 WHERE client = 'К-000004' AND renewal_count = 2;

-- 19. CHECK chk_subscription_dates: окончание раньше начала
INSERT INTO subscription (client, tariff, start_date, end_date) VALUES ('К-000001', 'Стандарт', '2026-12-13', '2026-12-01');

-- 20. CHECK chk_trip_end_after_start (Б4): возврат раньше выдачи
INSERT INTO trip (client, bicycle, employee, start_time, end_time)
VALUES ('К-000001', 'WTU100001', 'Т-0001', '2026-12-13 10:00+03', '2026-12-13 09:00+03');

-- 21. CHECK chk_trip_fine (Б6): отрицательный штраф
UPDATE trip SET fine = -100 WHERE trip_id = 1;

-- 22. CHECK chk_incident_repair_cost: отрицательная стоимость ремонта
INSERT INTO incident (bicycle, employee, description, repair_cost) VALUES ('WTU100001', 'Т-0001', 'Тест', -1);

-- 23. NOT NULL: велосипед без модели
INSERT INTO bicycle (serial_number, condition, status, station, rack_number) VALUES ('WTU188888', 'исправен', 'доступен', 'Центральная', 1);

-- 24. RESTRICT: удалить станцию со стойками и велосипедами
DELETE FROM station WHERE name = 'Центральная';

-- 25. RESTRICT: удалить клиента с историей поездок
DELETE FROM client WHERE client_number = 'К-000001';

-- 26. RESTRICT на справочник значений: удалить статус, назначенный велосипедам
DELETE FROM bicycle_status WHERE name = 'списан';

-- 27. SET NULL против CHECK Б10: удалить станцию, за которой закреплён оператор.
--     Стойку Вокзальной сначала освобождаем и удаляем внутри транзакции,
--     чтобы мешал только оператор Т-0005; транзакция откатывается.
BEGIN;
UPDATE bicycle SET station = 'Центральная', rack_number = 3 WHERE station = 'Вокзальная';
DELETE FROM rack WHERE station = 'Вокзальная';
DELETE FROM station WHERE name = 'Вокзальная';
ROLLBACK;

-- 28. IDENTITY GENERATED ALWAYS: номер поездки вручную
INSERT INTO trip (trip_id, client, bicycle, employee) VALUES (1000, 'К-000001', 'WTU100001', 'Т-0001');
