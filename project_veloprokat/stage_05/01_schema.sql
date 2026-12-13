-- =====================================================================
-- Этап 5. Реализация — «Система учёта и обслуживания в велопрокате»
-- 01_schema.sql — DDL: таблицы, ограничения, индексы, представления.
-- СУБД: PostgreSQL 17, кодировка базы UTF8.
-- Выполняется сверху вниз на чистой базе. Порядок: справочники →
-- таблицы, которые на них ссылаются → индексы → представления.
-- Все ограничения названы: pk_ / fk_ / chk_ / uq_ — имя попадает в
-- сообщение об ошибке и сразу говорит, какое правило нарушено.
-- =====================================================================

DROP VIEW  IF EXISTS v_available_bicycles, v_active_trips, v_station_load_by_day,
                     v_incident_report, v_operator_stats CASCADE;
DROP TABLE IF EXISTS incident, trip, subscription, bicycle, employee, phone, client,
                     tariff, rack, station,
                     client_type, position, bicycle_condition, bicycle_status CASCADE;

-- ---------------------------------------------------------------------
-- 1. Справочники значений (этап 3: вместо CHECK IN)
-- ---------------------------------------------------------------------
CREATE TABLE client_type (
    name         VARCHAR(20)  CONSTRAINT pk_client_type PRIMARY KEY,
    description  VARCHAR(200)
);

CREATE TABLE position (
    name         VARCHAR(20)  CONSTRAINT pk_position PRIMARY KEY,
    description  VARCHAR(200)
);

CREATE TABLE bicycle_condition (
    name         VARCHAR(20)  CONSTRAINT pk_bicycle_condition PRIMARY KEY,
    description  VARCHAR(200)
);

CREATE TABLE bicycle_status (
    name         VARCHAR(20)  CONSTRAINT pk_bicycle_status PRIMARY KEY,
    description  VARCHAR(200)
);

-- ---------------------------------------------------------------------
-- 2. Справочники предметной области
-- ---------------------------------------------------------------------
CREATE TABLE station (
    name      VARCHAR(100) CONSTRAINT pk_station PRIMARY KEY,
    address   VARCHAR(200) NOT NULL,
    capacity  INTEGER      NOT NULL CONSTRAINT chk_station_capacity CHECK (capacity > 0)
);

-- Стойка — слабая сущность: PK = ключ станции + номер
CREATE TABLE rack (
    station   VARCHAR(100) NOT NULL,
    number    INTEGER      NOT NULL CONSTRAINT chk_rack_number   CHECK (number > 0),
    capacity  INTEGER      NOT NULL CONSTRAINT chk_rack_capacity CHECK (capacity > 0),
    CONSTRAINT pk_rack PRIMARY KEY (station, number),
    CONSTRAINT fk_rack_station FOREIGN KEY (station)
        REFERENCES station (name) ON UPDATE CASCADE ON DELETE RESTRICT
);

CREATE TABLE tariff (
    name           VARCHAR(50)   CONSTRAINT pk_tariff PRIMARY KEY,
    price          NUMERIC(10,2) NOT NULL CONSTRAINT chk_tariff_price CHECK (price >= 0),
    duration_days  INTEGER       NOT NULL
                   CONSTRAINT chk_tariff_duration CHECK (duration_days BETWEEN 1 AND 365)  -- Б3
);

-- ---------------------------------------------------------------------
-- 3. Клиенты и сотрудники
-- ---------------------------------------------------------------------
CREATE TABLE client (
    client_number      VARCHAR(10) CONSTRAINT pk_client PRIMARY KEY,                -- Б9
    last_name          VARCHAR(50) NOT NULL,
    first_name         VARCHAR(50) NOT NULL,
    patronymic         VARCHAR(50),
    birth_date         DATE        NOT NULL,
    client_type        VARCHAR(20) NOT NULL,
    registration_date  DATE        NOT NULL DEFAULT CURRENT_DATE,
    CONSTRAINT fk_client_type FOREIGN KEY (client_type)
        REFERENCES client_type (name) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_client_birth_before_registration CHECK (birth_date < registration_date)
);

-- Телефон — вынесенный многозначный атрибут клиента
CREATE TABLE phone (
    number  VARCHAR(20) CONSTRAINT pk_phone PRIMARY KEY,
    client  VARCHAR(10) NOT NULL,
    CONSTRAINT fk_phone_client FOREIGN KEY (client)
        REFERENCES client (client_number) ON UPDATE CASCADE ON DELETE CASCADE
);

CREATE TABLE employee (
    employee_number  VARCHAR(10)  CONSTRAINT pk_employee PRIMARY KEY,            -- Б11
    last_name        VARCHAR(50)  NOT NULL,
    first_name       VARCHAR(50)  NOT NULL,
    patronymic       VARCHAR(50),
    position         VARCHAR(20)  NOT NULL,
    station          VARCHAR(100),
    CONSTRAINT fk_employee_position FOREIGN KEY (position)
        REFERENCES position (name) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_employee_station FOREIGN KEY (station)
        REFERENCES station (name) ON UPDATE CASCADE ON DELETE SET NULL,
    -- Б10: у оператора станция обязательна
    CONSTRAINT chk_operator_has_station CHECK (position <> 'оператор' OR station IS NOT NULL)
);

-- ---------------------------------------------------------------------
-- 4. Велосипеды
-- ---------------------------------------------------------------------
CREATE TABLE bicycle (
    serial_number  VARCHAR(30)  CONSTRAINT pk_bicycle PRIMARY KEY,               -- Б8
    model          VARCHAR(100) NOT NULL,
    condition      VARCHAR(20)  NOT NULL,
    status         VARCHAR(20)  NOT NULL,
    station        VARCHAR(100) NOT NULL,
    rack_number    INTEGER      NOT NULL,
    CONSTRAINT fk_bicycle_condition FOREIGN KEY (condition)
        REFERENCES bicycle_condition (name) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_bicycle_status FOREIGN KEY (status)
        REFERENCES bicycle_status (name) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_bicycle_station FOREIGN KEY (station)
        REFERENCES station (name) ON UPDATE CASCADE ON DELETE RESTRICT,
    -- «станция» входит в оба FK: велосипед не может стоять в стойке чужой станции
    CONSTRAINT fk_bicycle_rack FOREIGN KEY (station, rack_number)
        REFERENCES rack (station, number) ON UPDATE CASCADE ON DELETE RESTRICT
);

-- ---------------------------------------------------------------------
-- 5. Промежуточные таблицы бывших связей M:N
-- ---------------------------------------------------------------------
CREATE TABLE subscription (
    subscription_number  INTEGER GENERATED ALWAYS AS IDENTITY
                         CONSTRAINT pk_subscription PRIMARY KEY,
    client               VARCHAR(10) NOT NULL,
    tariff               VARCHAR(50) NOT NULL,
    start_date           DATE        NOT NULL,
    end_date             DATE        NOT NULL,
    renewal_count        SMALLINT    NOT NULL DEFAULT 0
                         CONSTRAINT chk_subscription_renewals CHECK (renewal_count BETWEEN 0 AND 2),  -- Б7
    CONSTRAINT fk_subscription_client FOREIGN KEY (client)
        REFERENCES client (client_number) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_subscription_tariff FOREIGN KEY (tariff)
        REFERENCES tariff (name) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_subscription_dates CHECK (end_date > start_date)
);

CREATE TABLE trip (
    trip_id     INTEGER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_trip PRIMARY KEY,
    client      VARCHAR(10)   NOT NULL,
    bicycle     VARCHAR(30)   NOT NULL,
    employee    VARCHAR(10)   NOT NULL,
    start_time  TIMESTAMPTZ   NOT NULL DEFAULT now(),
    end_time    TIMESTAMPTZ,                                   -- NULL = поездка активна
    fine        NUMERIC(10,2) CONSTRAINT chk_trip_fine CHECK (fine >= 0),   -- NULL = не начислялся; Б6
    CONSTRAINT fk_trip_client FOREIGN KEY (client)
        REFERENCES client (client_number) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_trip_bicycle FOREIGN KEY (bicycle)
        REFERENCES bicycle (serial_number) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_trip_employee FOREIGN KEY (employee)
        REFERENCES employee (employee_number) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_trip_end_after_start CHECK (end_time IS NULL OR end_time >= start_time)  -- Б4
);

CREATE TABLE incident (
    incident_id    INTEGER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_incident PRIMARY KEY,
    bicycle        VARCHAR(30)   NOT NULL,
    employee       VARCHAR(10)   NOT NULL,
    incident_date  DATE          NOT NULL DEFAULT CURRENT_DATE,
    description    TEXT          NOT NULL,
    repair_cost    NUMERIC(10,2) CONSTRAINT chk_incident_repair_cost CHECK (repair_cost >= 0),
    CONSTRAINT fk_incident_bicycle FOREIGN KEY (bicycle)
        REFERENCES bicycle (serial_number) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_incident_employee FOREIGN KEY (employee)
        REFERENCES employee (employee_number) ON UPDATE CASCADE ON DELETE RESTRICT
);

-- ---------------------------------------------------------------------
-- 6. Индексы (этап 4): у каждого — целевой запрос
-- ---------------------------------------------------------------------
-- П1: доступные велосипеды на станции; покрывает и FK на станцию
CREATE INDEX idx_bicycle_station_status ON bicycle (station, status);
-- Б1 + П3: велосипед не может быть в двух активных поездках
CREATE UNIQUE INDEX uq_trip_active_bicycle ON trip (bicycle) WHERE end_time IS NULL;
-- Б2 + П5: у клиента не более одной активной поездки
CREATE UNIQUE INDEX uq_trip_active_client  ON trip (client)  WHERE end_time IS NULL;
-- История поездок клиента, новые сверху; покрывает FK client
CREATE INDEX idx_trip_client_start ON trip (client, start_time DESC);
-- П4: загрузка станций за период
CREATE INDEX idx_trip_start_time ON trip (start_time);
-- Действующий абонемент клиента; покрывает FK client
CREATE INDEX idx_subscription_client ON subscription (client, end_date);
-- Телефоны клиента; нужен для ON DELETE CASCADE
CREATE INDEX idx_phone_client ON phone (client);

-- ---------------------------------------------------------------------
-- 7. Представления для экранов и типовых отчётов
--    Псевдонимы колонок — русские: они становятся заголовками при выгрузке.
-- ---------------------------------------------------------------------

-- Экран оператора: доступные к выдаче велосипеды (П1 + правило Б5)
CREATE VIEW v_available_bicycles AS
SELECT b.station       AS "Станция",
       b.rack_number   AS "Стойка",
       b.serial_number AS "Серийный номер",
       b.model         AS "Модель"
FROM bicycle b
WHERE b.status = 'доступен'
  AND b.condition = 'исправен';

-- Экран оператора: активные поездки с длительностью
CREATE VIEW v_active_trips AS
SELECT t.trip_id                                              AS "Поездка",
       c.last_name || ' ' || c.first_name                      AS "Клиент",
       t.bicycle                                               AS "Велосипед",
       b.station                                               AS "Станция выдачи",
       t.start_time                                            AS "Начало",
       date_trunc('minute', now() - t.start_time)              AS "В пути"
FROM trip t
JOIN client  c ON c.client_number = t.client
JOIN bicycle b ON b.serial_number = t.bicycle
WHERE t.end_time IS NULL;

-- Отчёт: загрузка станций по дням (П4). Станция поездки — станция,
-- за которой закреплён оператор, оформивший выдачу.
CREATE VIEW v_station_load_by_day AS
SELECT e.station                                    AS "Станция",
       t.start_time::date                           AS "Дата",
       COUNT(*)                                     AS "Поездок",
       COUNT(DISTINCT t.client)                     AS "Клиентов",
       ROUND(AVG(EXTRACT(EPOCH FROM t.end_time - t.start_time) / 60))
                                                    AS "Средняя длительность, мин",
       COALESCE(SUM(t.fine), 0)                     AS "Штрафы, руб"
FROM trip t
JOIN employee e ON e.employee_number = t.employee
GROUP BY e.station, t.start_time::date;

-- Отчёт: инциденты с велосипедом и ответственным
CREATE VIEW v_incident_report AS
SELECT i.incident_id                          AS "Инцидент",
       i.incident_date                        AS "Дата",
       i.bicycle                              AS "Велосипед",
       b.model                                AS "Модель",
       e.last_name || ' ' || e.first_name     AS "Зафиксировал",
       i.description                          AS "Описание",
       COALESCE(i.repair_cost::text, 'не оценена') AS "Стоимость ремонта"
FROM incident i
JOIN bicycle  b ON b.serial_number   = i.bicycle
JOIN employee e ON e.employee_number = i.employee;

-- Отчёт: работа операторов (LEFT JOIN — оператор без выдач тоже в отчёте)
CREATE VIEW v_operator_stats AS
SELECT e.last_name || ' ' || e.first_name                  AS "Оператор",
       e.station                                           AS "Станция",
       COUNT(t.trip_id)                                    AS "Выдач всего",
       COUNT(t.trip_id) FILTER (WHERE t.end_time IS NULL)  AS "Активных",
       COALESCE(SUM(t.fine), 0)                            AS "Штрафы, руб"
FROM employee e
LEFT JOIN trip t ON t.employee = e.employee_number
WHERE e.position = 'оператор'
GROUP BY e.employee_number, e.last_name, e.first_name, e.station;
