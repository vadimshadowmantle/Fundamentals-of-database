-- =====================================================================
-- Этап 4. Физическое проектирование — «Система учёта и обслуживания
-- в велопрокате». СУБД: PostgreSQL 17, кодировка базы UTF8.
--
-- Схема конкретизирует логическую модель этапа 3 (14 таблиц в 3NF:
-- 10 из сущностей ER-модели + 4 справочника значений):
-- абстрактные типы → типы PostgreSQL, плюс индексы под частые запросы
-- этапа 1 (П1–П5). Структура таблиц не меняется.
-- =====================================================================

DROP TABLE IF EXISTS incident, trip, subscription, bicycle, employee,
                     phone, client, tariff, rack, station,
                     client_type, position, bicycle_condition, bicycle_status CASCADE;

-- ---------------------------------------------------------------------
-- Справочники значений (вместо CHECK IN): PK — само значение
-- ---------------------------------------------------------------------

-- Тип клиента
CREATE TABLE client_type (
    name         VARCHAR(20)  PRIMARY KEY,
    description  VARCHAR(200)                 -- пояснение для оператора
);

-- Должность
CREATE TABLE position (
    name         VARCHAR(20)  PRIMARY KEY,
    description  VARCHAR(200)
);

-- Состояние велосипеда
CREATE TABLE bicycle_condition (
    name         VARCHAR(20)  PRIMARY KEY,
    description  VARCHAR(200)
);

-- Статус велосипеда
CREATE TABLE bicycle_status (
    name         VARCHAR(20)  PRIMARY KEY,
    description  VARCHAR(200)
);

-- Начальное наполнение справочников (этап 3); новые значения — INSERT
INSERT INTO client_type (name, description) VALUES
    ('разовый',     'Берёт велосипед без абонемента, оплата за поездку'),
    ('абонентский', 'Пользуется действующим абонементом');
INSERT INTO position (name, description) VALUES
    ('оператор',      'Оформляет выдачу и возврат, закреплён за станцией'),
    ('администратор', 'Управляет станциями, тарифами, сотрудниками и отчётами');
INSERT INTO bicycle_condition (name, description) VALUES
    ('исправен',        'Можно выдавать'),
    ('требует осмотра', 'Нужна проверка механиком перед выдачей'),
    ('повреждён',       'Выдача запрещена до ремонта');
INSERT INTO bicycle_status (name, description) VALUES
    ('доступен',  'Стоит в стойке, можно выдать'),
    ('выдан',     'Находится в активной поездке'),
    ('в ремонте', 'Снят с выдачи на ремонт'),
    ('списан',    'Выведен из эксплуатации, хранится для истории');

-- ---------------------------------------------------------------------
-- Справочники
-- ---------------------------------------------------------------------

-- Станция
CREATE TABLE station (
    name      VARCHAR(100) PRIMARY KEY,
    address   VARCHAR(200) NOT NULL,
    capacity  INTEGER      NOT NULL CHECK (capacity > 0)
);

-- Стойка — слабая сущность: PK = ключ станции + номер стойки
CREATE TABLE rack (
    station   VARCHAR(100) NOT NULL
              REFERENCES station (name) ON UPDATE CASCADE ON DELETE RESTRICT,
    number    INTEGER      NOT NULL CHECK (number > 0),
    capacity  INTEGER      NOT NULL CHECK (capacity > 0),
    PRIMARY KEY (station, number)
);

-- Тариф
CREATE TABLE tariff (
    name           VARCHAR(50)   PRIMARY KEY,
    price          NUMERIC(10,2) NOT NULL CHECK (price >= 0),
    duration_days  INTEGER       NOT NULL CHECK (duration_days BETWEEN 1 AND 365)  -- Б3
);

-- ---------------------------------------------------------------------
-- Клиенты и сотрудники
-- ---------------------------------------------------------------------

-- Клиент
CREATE TABLE client (
    client_number      VARCHAR(10)  PRIMARY KEY,                                    -- Б9
    last_name          VARCHAR(50)  NOT NULL,
    first_name         VARCHAR(50)  NOT NULL,
    patronymic         VARCHAR(50),
    birth_date         DATE         NOT NULL,
    client_type        VARCHAR(20)  NOT NULL
                       REFERENCES client_type (name) ON UPDATE CASCADE ON DELETE RESTRICT,
    registration_date  DATE         NOT NULL DEFAULT CURRENT_DATE,
    CHECK (birth_date < registration_date)
);

-- Телефон — вынесенный многозначный атрибут клиента
CREATE TABLE phone (
    number  VARCHAR(20) PRIMARY KEY,
    client  VARCHAR(10) NOT NULL
            REFERENCES client (client_number) ON UPDATE CASCADE ON DELETE CASCADE
);

-- Сотрудник
CREATE TABLE employee (
    employee_number  VARCHAR(10)  PRIMARY KEY,                                      -- Б11
    last_name        VARCHAR(50)  NOT NULL,
    first_name       VARCHAR(50)  NOT NULL,
    patronymic       VARCHAR(50),
    position         VARCHAR(20)  NOT NULL
                     REFERENCES position (name) ON UPDATE CASCADE ON DELETE RESTRICT,
    station          VARCHAR(100)
                     REFERENCES station (name) ON UPDATE CASCADE ON DELETE SET NULL,
    -- Б10; 'оператор' — значение справочника position (PK хранится в строке,
    -- поэтому CHECK остаётся проверкой одной строки, без подзапроса)
    CHECK (position <> 'оператор' OR station IS NOT NULL)
);

-- ---------------------------------------------------------------------
-- Велосипеды
-- ---------------------------------------------------------------------

CREATE TABLE bicycle (
    serial_number  VARCHAR(30)  PRIMARY KEY,                                        -- Б8
    model          VARCHAR(100) NOT NULL,
    condition      VARCHAR(20)  NOT NULL
                   REFERENCES bicycle_condition (name) ON UPDATE CASCADE ON DELETE RESTRICT,
    status         VARCHAR(20)  NOT NULL
                   REFERENCES bicycle_status (name) ON UPDATE CASCADE ON DELETE RESTRICT,
    station        VARCHAR(100) NOT NULL
                   REFERENCES station (name) ON UPDATE CASCADE ON DELETE RESTRICT,
    rack_number    INTEGER      NOT NULL,
    -- «станция» входит в оба FK: велосипед не может стоять в стойке чужой станции
    FOREIGN KEY (station, rack_number)
        REFERENCES rack (station, number) ON UPDATE CASCADE ON DELETE RESTRICT
);

-- ---------------------------------------------------------------------
-- Промежуточные таблицы бывших связей M:N
-- ---------------------------------------------------------------------

-- Абонемент (Клиент ↔ Тариф)
CREATE TABLE subscription (
    subscription_number  INTEGER  GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    client               VARCHAR(10) NOT NULL
                         REFERENCES client (client_number) ON UPDATE CASCADE ON DELETE RESTRICT,
    tariff               VARCHAR(50) NOT NULL
                         REFERENCES tariff (name) ON UPDATE CASCADE ON DELETE RESTRICT,
    start_date           DATE     NOT NULL,
    end_date             DATE     NOT NULL,
    renewal_count        SMALLINT NOT NULL DEFAULT 0
                         CHECK (renewal_count BETWEEN 0 AND 2),                     -- Б7
    CHECK (end_date > start_date)
);

-- Поездка (Клиент ↔ Велосипед, + сотрудник, оформивший выдачу)
CREATE TABLE trip (
    trip_id     INTEGER     GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    client      VARCHAR(10) NOT NULL
                REFERENCES client (client_number) ON UPDATE CASCADE ON DELETE RESTRICT,
    bicycle     VARCHAR(30) NOT NULL
                REFERENCES bicycle (serial_number) ON UPDATE CASCADE ON DELETE RESTRICT,
    employee    VARCHAR(10) NOT NULL
                REFERENCES employee (employee_number) ON UPDATE CASCADE ON DELETE RESTRICT,
    start_time  TIMESTAMPTZ NOT NULL DEFAULT now(),
    end_time    TIMESTAMPTZ,                         -- NULL = поездка активна
    fine        NUMERIC(10,2) CHECK (fine >= 0),     -- NULL = штраф не начислялся   Б6
    CHECK (end_time IS NULL OR end_time >= start_time)                              -- Б4
);

-- Инцидент (Велосипед ↔ Сотрудник)
CREATE TABLE incident (
    incident_id    INTEGER       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    bicycle        VARCHAR(30)   NOT NULL
                   REFERENCES bicycle (serial_number) ON UPDATE CASCADE ON DELETE RESTRICT,
    employee       VARCHAR(10)   NOT NULL
                   REFERENCES employee (employee_number) ON UPDATE CASCADE ON DELETE RESTRICT,
    incident_date  DATE          NOT NULL DEFAULT CURRENT_DATE,
    description    TEXT          NOT NULL,
    repair_cost    NUMERIC(10,2) CHECK (repair_cost >= 0)   -- NULL = ещё не оценена
);

-- =====================================================================
-- Индексы (сверх автоматических индексов PK). У каждого — целевой запрос.
-- =====================================================================

-- П1: поиск доступных велосипедов на станции (600 раз/день, ≤ 200 мс).
-- Обе колонки сравниваются на равенство; «станция» первой — индекс
-- заодно обслуживает FK на станцию.
CREATE INDEX idx_bicycle_station_status ON bicycle (station, status);

-- Б1 + П3: велосипед не может быть в двух активных поездках;
-- проверка «не выдан ли уже» (≤ 50 мс) идёт по этому индексу.
CREATE UNIQUE INDEX uniq_trip_active_bicycle ON trip (bicycle)
    WHERE end_time IS NULL;

-- Б2 + П5: у клиента не более одной активной поездки;
-- «мои активные поездки» (≤ 300 мс) идёт по этому индексу.
CREATE UNIQUE INDEX uniq_trip_active_client ON trip (client)
    WHERE end_time IS NULL;

-- «Просмотр своих поездок» (300 раз/день): история клиента, новые сверху.
-- Заодно индекс по FK client (проверка RESTRICT при удалении клиента).
CREATE INDEX idx_trip_client_start ON trip (client, start_time DESC);

-- П4: отчёт по загрузке станций за квартал — диапазон по времени начала.
CREATE INDEX idx_trip_start_time ON trip (start_time);

-- Проверка действующего абонемента клиента при выдаче и покупке;
-- заодно индекс по FK client.
CREATE INDEX idx_subscription_client ON subscription (client, end_date);

-- «Телефоны клиента»; без него ON DELETE CASCADE клиента сканировал бы
-- всю таблицу телефонов.
CREATE INDEX idx_phone_client ON phone (client);
