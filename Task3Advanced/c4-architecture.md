# Целевая архитектура "Будущее 2.0" (горизонт 3 года), модель C4

Документ описывает целевое состояние IT-ландшафта через 36 месяцев:
слабосвязанная событийная платформа, домены владеют своими данными (Data Mesh),
аналитика строится на потоках событий и Lakehouse, сотрудники работают с данными
через портал самообслуживания. Camel ESB и SQL Server DWH на этапе миграции
остаются только "мостами совместимости" и к концу третьего года выводятся из критического пути.

Содержание:

1. [Исходное состояние](#1-исходное-состояние)
2. [Ключевые архитектурные решения](#2-ключевые-архитектурные-решения)
3. [C4 уровень 1 - контекст](#3-c4-уровень-1---контекст)
4. [C4 уровень 2 - контейнеры (целевое состояние)](#4-c4-уровень-2---контейнеры-целевое-состояние)
5. [C4 уровень 3 - компоненты](#5-c4-уровень-3---компоненты)
6. [Как меняются ключевые системы при масштабировании](#6-как-меняются-ключевые-системы-при-масштабировании)
7. [Подключение нового бизнес-направления и нового региона](#7-подключение-нового-бизнес-направления-и-нового-региона)

---

## 1. Исходное состояние

```mermaid
flowchart TB
    OP["Клиентский интерфейс оператора<br/>PowerBuilder"]
    DWH[("DWH<br/>MS SQL Server 2008<br/>+ бизнес-логика в хранимых процедурах")]
    BI["BI-система<br/>Power BI + кастомизации"]
    ESB["ESB<br/>Apache Camel"]
    AI["ИИ-сервисы<br/>Python"]
    FT["Финтех-сервисы<br/>Go / Java"]
    INT["Внутренние сервисы<br/>финансы, управление клиниками"]

    OP -- "медицинские данные, снимки" --> DWH
    DWH -- "данные" --> BI
    DWH <--> ESB
    AI <-- "медицинские данные" --> ESB
    ESB <-- "финансовые данные" --> FT
    ESB -- "внутренние финансовые данные,<br/>управление клиниками" --> INT
```

Проблемы, которые решает целевая архитектура:

| Проблема | Следствие |
| --- | --- |
| DWH - одновременно OLTP для операторов, интеграционный хаб и аналитическое хранилище | Любое изменение бизнес-логики идет через одну команду DWH, отчеты часами конкурируют с операционной нагрузкой |
| Бизнес-логика финтеха и ИИ внутри DWH | Новое направление = новые процедуры в DWH, рост связности и time-to-market |
| Точечные синхронные интеграции через Camel | Каскадные отказы, сложно масштабировать, нет единого контракта данных |
| SQL Server 2008 и PowerBuilder - вне поддержки | Уязвимости, нет специалистов, нельзя переехать в облако "как есть" |
| Power BI поверх монолитного DWH | Сотни кастомизаций, нет self-service, риски лицензирования |
| Медицинские и финансовые данные в одной БД | Сложно обеспечить требования 152-ФЗ, 323-ФЗ (врачебная тайна), требования ЦБ |

## 2. Ключевые архитектурные решения

| N | Решение | Обоснование |
| --- | --- | --- |
| AD-1 | Облако - Yandex Cloud, отдельное облако/каталог на домен и среду, 3 зоны доступности | Локализация данных (152-ФЗ), аттестованный сегмент для ПДн и медданных, независимость доменов |
| AD-2 | Интеграция доменов через события (Apache Kafka, Managed Service for Kafka) + Schema Registry + DLQ | Слабая связность, near-real-time, воспроизводимость (replay) |
| AD-3 | Публикация событий из сервисов через Transactional Outbox + CDC (Debezium) | Гарантия "записал в БД <-> опубликовал событие" без распределенных транзакций |
| AD-4 | Data Mesh: домены владеют data products, платформа данных - общая self-service инфраструктура | Масштабирование аналитики по числу направлений без роста центральной команды |
| AD-5 | Lakehouse: Object Storage + Apache Iceberg + каталог Nessie, движок запросов Trino, ClickHouse для потоковых витрин | Разделение хранения и вычислений, ACID-таблицы, time travel, открытые форматы |
| AD-6 | Потоковая обработка - Apache Flink | Потоковые витрины и агрегаты с задержкой секунды-минуты |
| AD-7 | Портал самообслуживания: каталог DataHub + семантический слой Cube + BI Apache Superset / Yandex DataLens + сервис доступа | Поиск данных, запрос доступа, готовые отчеты и конструктор в одном месте |
| AD-8 | Доступ к данным: ABAC (домен, роль, регион, уровень доступа), row/column-level security, маскирование ПДн | "Отчет в пределах своего уровня доступа" |
| AD-9 | Медицинские карты, истории болезней, снимки (PACS) - в изолированном защищенном контуре, в Lakehouse и портал не попадают | Требование бизнеса + врачебная тайна |
| AD-10 | Anti-Corruption Layer для Camel и DWH на этапе миграции; затем Retire | Новые домены не зависят от модели легаси |
| AD-11 | PowerBuilder -> web-приложение оператора клиники (Refactor); SQL Server 2008 DWH -> Retire; Power BI -> Superset/DataLens | Устаревшие и неподдерживаемые технологии, лицензионные риски |

## 3. C4 уровень 1 - контекст

```mermaid
flowchart TB
    subgraph People["Пользователи"]
        U1["Пациент / клиент банка<br/>[Person]"]
        U2["Оператор и врач клиники<br/>[Person]"]
        U3["Бизнес-пользователь, аналитик<br/>головной офис, домены<br/>[Person]"]
        U4["Data Engineer / Data Product Owner<br/>[Person]"]
    end

    SYS["Цифровая платформа Будущее 2.0<br/>[Software System]<br/>медицина, ИИ-диагностика, финтех,<br/>событийная интеграция, Data Mesh, портал данных"]

    subgraph Ext["Внешние системы"]
        E1["ЕГИСЗ, ФОМС, страховые<br/>[External]"]
        E2["ЦБ РФ, НСПК / СБП, БКИ<br/>[External]"]
        E3["Фармкомпании<br/>[External, будущие домены]"]
        E4["Производитель мед. оборудования<br/>телеметрия устройств<br/>[External, будущий домен]"]
        E5["Платежные провайдеры, Госуслуги/ЕСИА<br/>[External]"]
    end

    U1 -- "запись, оплата, кредиты, результаты" --> SYS
    U2 -- "прием, диагностика, лечение" --> SYS
    U3 -- "отчеты, конструктор отчетов" --> SYS
    U4 -- "публикация data products" --> SYS
    SYS -- "регистры, отчетность" --> E1
    SYS -- "регуляторная отчетность, платежи, кредитные истории" --> E2
    E3 -- "события поставок, каталог препаратов" --> SYS
    E4 -- "события и телеметрия устройств" --> SYS
    SYS -- "идентификация, платежи" --> E5
```

## 4. C4 уровень 2 - контейнеры (целевое состояние)

Диаграмма разбита на две части, чтобы оставаться читаемой:
4.1 - операционные домены и событийная платформа, 4.2 - платформа данных и портал самообслуживания.

### 4.1. Домены и событийная платформа

```mermaid
flowchart TB
    subgraph Channels["Каналы"]
        WEB["Клиентский портал и мобильное приложение<br/>[Container: React / Kotlin / Swift]"]
        OPUI["Рабочее место оператора и врача<br/>[Container: React SPA]<br/>заменяет PowerBuilder"]
        GW["API Gateway<br/>[Container: Yandex API Gateway / Kong]<br/>OAuth2, rate limit"]
    end

    subgraph Clinic["Домен Клиники"]
        CL1["Patient Flow Service<br/>[Container: Java / Spring]<br/>регистрация, запись, визиты"]
        CL1DB[("PostgreSQL<br/>+ outbox")]
        CL2["Inventory Service<br/>[Container: Java]<br/>склад, оборудование"]
        CL2DB[("PostgreSQL<br/>+ outbox")]
    end

    subgraph Medical["Защищенный контур: Медицинские данные"]
        EHR["EHR Service<br/>[Container: Java]<br/>медкарты, истории болезни"]
        EHRDB[("PostgreSQL<br/>шифрование, аудит")]
        PACS[("PACS / Object Storage<br/>DICOM-снимки")]
    end

    subgraph AIdom["Домен ИИ-сервисы"]
        AI1["Diagnostics Orchestrator<br/>[Container: Python / FastAPI]"]
        AI2["Model Serving<br/>[Container: Python, GPU, KServe]"]
        AI3["Feature Store / MLflow<br/>[Container]"]
    end

    subgraph Fintech["Домен Финтех (банк)"]
        FT1["Accounts and Payments<br/>[Container: Go]"]
        FT2["Lending Service<br/>[Container: Java]<br/>кредиты, договоры"]
        FT3["Billing Service<br/>[Container: Go]<br/>счета за мед. услуги"]
        FTDB[("PostgreSQL per service<br/>+ outbox")]
    end

    subgraph HQ["Домен Головной офис"]
        HQ1["Finance and Accounting<br/>[Container: Java]<br/>главная книга, консолидация"]
        HQ2["HR Service<br/>[Container: Java]"]
        HQDB[("PostgreSQL<br/>+ outbox")]
    end

    subgraph NewDom["Новые домены (год 2-3)"]
        PH["Pharma Supply<br/>[Container]"]
        DEV["Device Telemetry<br/>[Container: Go]<br/>IoT-шлюз"]
    end

    subgraph EventPlatform["Событийная платформа (Platform team)"]
        K["Event Broker<br/>[Container: Managed Apache Kafka]<br/>топики по доменам, DLQ, retry"]
        SR["Schema Registry<br/>[Container: Karapace]<br/>Avro/Protobuf, совместимость"]
        CDC["CDC Connectors<br/>[Container: Debezium / Kafka Connect]<br/>outbox и легаси БД"]
        EC["Event Catalog<br/>[Container: AsyncAPI + DataHub]"]
    end

    subgraph Legacy["Мосты совместимости (до месяца 30-36)"]
        ACL["Anti-Corruption Layer<br/>[Container: Java / Spring]<br/>трансляция моделей"]
        CAMEL["Apache Camel ESB<br/>[Legacy]"]
        MSSQL[("MS SQL Server 2008 DWH<br/>[Legacy, read-only -> Retire]")]
    end

    WEB --> GW
    OPUI --> GW
    GW --> CL1
    GW --> FT1
    GW --> FT2
    GW --> EHR

    CL1 --- CL1DB
    CL2 --- CL2DB
    EHR --- EHRDB
    EHR --- PACS
    FT1 --- FTDB
    FT2 --- FTDB
    FT3 --- FTDB
    HQ1 --- HQDB
    HQ2 --- HQDB

    CL1DB -. "outbox" .-> CDC
    CL2DB -. "outbox" .-> CDC
    FTDB -. "outbox" .-> CDC
    HQDB -. "outbox" .-> CDC
    MSSQL -. "CDC" .-> CDC
    CDC --> K
    K --- SR
    SR --- EC

    EHR -- "события без мед. содержимого<br/>(StudyCompleted, ссылки)" --> K
    AI1 -- "запрос снимков по ссылке<br/>mTLS, псевдонимизация" --> EHR
    K -- "StudyCompleted" --> AI1
    AI1 --> AI2
    AI2 --- AI3
    AI1 -- "AIStudyCompleted" --> K

    K <-- "события" --> FT3
    K <-- "события" --> HQ1
    K <-- "события" --> PH
    DEV --> K

    CAMEL <--> ACL
    ACL <--> K
```

### 4.2. Платформа данных и портал самообслуживания

```mermaid
flowchart TB
    K["Event Broker<br/>[Managed Apache Kafka]<br/>доменные события"]

    subgraph DataPlatform["Self-serve Data Platform (Platform team)"]
        FL["Stream Processing<br/>[Container: Apache Flink]<br/>потоковые витрины, агрегаты"]
        ING["Ingestion<br/>[Container: Kafka Connect S3/Iceberg sink]"]
        subgraph LH["Lakehouse"]
            S3[("Object Storage<br/>[Yandex Object Storage]<br/>bronze / silver / gold")]
            ICE["Table Format<br/>[Apache Iceberg]"]
            NES["Catalog<br/>[Nessie / Iceberg REST]<br/>ветки, версии"]
        end
        TR["Query Engine<br/>[Container: Trino]<br/>федеративные запросы"]
        CH[("Realtime Marts<br/>[Managed ClickHouse]<br/>near-real-time витрины")]
        AF["Orchestration<br/>[Container: Managed Airflow]"]
        DBT["Transformations<br/>[dbt, per domain repo]"]
        DQ["Data Quality<br/>[Container: Soda / Great Expectations]"]
    end

    subgraph DomainProducts["Data products доменов"]
        DP1["Клиники: patient-flow-daily,<br/>visits-realtime, inventory-stock"]
        DP2["Финтех: loans-portfolio,<br/>payments-realtime, billing"]
        DP3["Головной офис: finance-consolidated,<br/>hr-headcount"]
        DP4["ИИ: ai-studies-stats<br/>(агрегаты без мед. данных)"]
    end

    subgraph Portal["Портал самообслуживания (витрина данных)"]
        PUI["Data Portal UI<br/>[Container: React]<br/>поиск, отчеты, конструктор"]
        PAPI["Portal Backend<br/>[Container: Java / Spring]"]
        CAT["Data Catalog<br/>[Container: DataHub]<br/>метаданные, lineage, владельцы"]
        SEM["Semantic Layer<br/>[Container: Cube]<br/>метрики, единые определения"]
        BI["BI / Report Builder<br/>[Container: Apache Superset / DataLens]"]
        ACC["Access Service<br/>[Container: Java]<br/>заявки, согласования"]
    end

    subgraph Gov["Безопасность и управление"]
        IAM["Identity Provider<br/>[Container: Keycloak + Yandex IAM]"]
        POL["Policy Engine<br/>[Container: OPA / Apache Ranger]<br/>ABAC, RLS, маскирование"]
        AUD[("Audit Log<br/>[Yandex Audit Trails]")]
        KMS["KMS / Lockbox<br/>[ключи, секреты]"]
    end

    LEG[("MS SQL Server 2008 DWH<br/>[Legacy, read-only до Retire]")]

    K --> FL
    K --> ING
    FL --> CH
    FL --> ICE
    ING --> ICE
    ICE --- S3
    ICE --- NES
    AF --> DBT
    DBT --> TR
    DQ --> TR
    TR --> ICE
    LEG -. "однократная и инкрементальная<br/>миграция истории" .-> ICE

    DP1 -.-> ICE
    DP2 -.-> ICE
    DP3 -.-> ICE
    DP4 -.-> ICE
    DP1 -.-> CH
    DP2 -.-> CH

    PUI --> PAPI
    PAPI --> CAT
    PAPI --> ACC
    PAPI --> BI
    BI --> SEM
    SEM --> TR
    SEM --> CH
    CAT -- "сбор метаданных, lineage" --> TR
    CAT -- "схемы событий" --> K

    PAPI --> IAM
    ACC --> POL
    SEM --> POL
    TR --> POL
    POL --> AUD
    S3 --- KMS
```

### 4.3. Описание контейнеров

| Контейнер | Технология | Ответственность | Владелец |
| --- | --- | --- | --- |
| Рабочее место оператора и врача | React SPA | Замена PowerBuilder: регистрация, расписание, прием | Домен Клиники |
| API Gateway | Yandex API Gateway / Kong | Единая точка входа для синхронных API, OAuth2, лимиты | Platform |
| Patient Flow Service | Java/Spring + PostgreSQL | Регистрация пациентов, запись, визиты, outbox событий | Домен Клиники |
| Inventory Service | Java + PostgreSQL | Склад, оборудование, расходники | Домен Клиники |
| EHR Service, PACS | Java, PostgreSQL, Object Storage | Медкарты, истории болезни, снимки. Защищенный контур, наружу - только события-факты без медицинского содержания | Домен Медданные |
| Diagnostics Orchestrator, Model Serving | Python, FastAPI, KServe, GPU | Прием заявок на исследования, инференс моделей, публикация результатов | Домен ИИ |
| Accounts and Payments, Lending, Billing | Go, Java, PostgreSQL | Банковские продукты, кредиты, счета за медуслуги | Домен Финтех |
| Finance and Accounting, HR | Java, PostgreSQL | Главная книга, консолидация, персонал | Головной офис |
| Event Broker | Managed Apache Kafka | Доменные топики, DLQ, retry-топики, хранение 7-30 дней, compaction для справочников | Platform |
| Schema Registry, Event Catalog | Karapace, AsyncAPI, DataHub | Контракты событий, проверка совместимости в CI, поиск событий | Platform |
| CDC Connectors | Debezium, Kafka Connect | Чтение outbox сервисов и изменений легаси DWH | Platform |
| Anti-Corruption Layer | Java/Spring | Перевод сообщений Camel/DWH в доменные события и обратно на период миграции | Platform + домены |
| Stream Processing | Apache Flink | Потоковые витрины, обогащение, дедупликация | Platform (движок), домены (джобы) |
| Lakehouse | Object Storage, Iceberg, Nessie | Хранение data products, слои bronze/silver/gold, time travel | Platform (инфраструктура), домены (данные) |
| Query Engine | Trino | SQL по Lakehouse и ClickHouse, федерация | Platform |
| Realtime Marts | Managed ClickHouse | Near-real-time витрины с задержкой меньше минуты | Platform + домены |
| Orchestration, Transformations, DQ | Airflow, dbt, Soda | Пакетные трансформации доменов, проверки качества как часть data product | Домены |
| Data Portal UI/Backend | React, Java | Единая точка входа: поиск, отчеты, конструктор, заявки на доступ | Data Platform team |
| Data Catalog | DataHub | Метаданные, владельцы, lineage, глоссарий, SLA data products | Data Governance |
| Semantic Layer | Cube | Единые бизнес-метрики (выручка, LTV, загрузка клиник) для всех отчетов | Data Governance + домены |
| BI / Report Builder | Apache Superset / DataLens | Дашборды и конструктор отчетов | Data Platform team |
| Access Service, Policy Engine | Java, OPA/Ranger | Заявки на доступ, ABAC, RLS по клинике/региону, маскирование ПДн | Security |
| Identity Provider, KMS, Audit | Keycloak, Yandex IAM, KMS, Lockbox, Audit Trails | Аутентификация, шифрование, аудит действий | Security |
| MS SQL Server 2008 DWH | Legacy | Read-only источник истории до завершения миграции, затем Retire | Platform |
| Apache Camel ESB | Legacy | Только мост для еще не мигрированных интеграций, затем Retire | Platform |

## 5. C4 уровень 3 - компоненты

### 5.1. Портал самообслуживания ("витрина данных")

```mermaid
flowchart TB
    USER["Бизнес-пользователь<br/>[Person]"]
    subgraph PortalBackend["Portal Backend [Container: Java / Spring Boot]"]
        C1["Auth Adapter<br/>[Component]<br/>OIDC, атрибуты пользователя:<br/>домен, роль, регион, уровень"]
        C2["Search Controller<br/>[Component]<br/>поиск data products и отчетов"]
        C3["Report Catalog<br/>[Component]<br/>готовые отчеты, избранное"]
        C4["Report Builder API<br/>[Component]<br/>конструктор: метрики x измерения x фильтры"]
        C5["Access Request Workflow<br/>[Component]<br/>заявка -> владелец data product -> security"]
        C6["Usage and Cost Tracker<br/>[Component]<br/>популярность, стоимость запросов"]
        C7["Notification Adapter<br/>[Component]"]
    end
    IAM["Keycloak<br/>[Container]"]
    CAT["DataHub<br/>[Container]"]
    SEM["Cube Semantic Layer<br/>[Container]"]
    BI["Superset / DataLens<br/>[Container]"]
    POL["Policy Engine<br/>[Container]"]
    K["Kafka<br/>[Container]"]

    USER --> C1
    C1 --> IAM
    C1 --> C2
    C2 --> CAT
    C1 --> C3
    C3 --> BI
    C1 --> C4
    C4 --> SEM
    SEM -- "запрос с атрибутами пользователя" --> POL
    C1 --> C5
    C5 --> POL
    C5 -- "AccessGranted / AccessRevoked" --> K
    C5 --> C7
    C4 --> C6
    C6 --> K
```

Ключевой сценарий "отчет в пределах уровня доступа":
пользователь выбирает метрики и измерения в Report Builder -> запрос уходит в Semantic Layer
с атрибутами пользователя из токена -> Policy Engine добавляет фильтры строк (клиника, регион,
юрлицо) и маскирует колонки с ПДн -> Trino / ClickHouse выполняют запрос -> результат в BI.
Медицинских данных в доступных источниках нет физически (AD-9).

### 5.2. Сервис домена с публикацией событий (на примере Lending Service)

```mermaid
flowchart TB
    GW["API Gateway<br/>[Container]"]
    subgraph Lending["Lending Service [Container: Java / Spring Boot]"]
        L1["Loan Application API<br/>[Component: REST]"]
        L2["Loan Application Aggregate<br/>[Component: доменная модель]"]
        L3["Scoring Client<br/>[Component]<br/>circuit breaker, timeout"]
        L4["Contract Aggregate<br/>[Component]"]
        L5["Outbox Writer<br/>[Component]<br/>запись события в той же транзакции"]
        L6["Event Consumer<br/>[Component]<br/>PatientRegistered, InvoiceIssued<br/>идемпотентность по event_id"]
        L7["Read Model / Projections<br/>[Component]"]
    end
    DB[("PostgreSQL<br/>loans, contracts, outbox, inbox")]
    CDC["Debezium<br/>[Container]"]
    K["Kafka<br/>fintech.lending.*, *.dlq"]
    SR["Schema Registry"]
    BKI["БКИ<br/>[External]"]

    GW --> L1
    L1 --> L2
    L2 --> L3
    L3 --> BKI
    L2 --> L4
    L2 --> L5
    L4 --> L5
    L5 --> DB
    L2 --> DB
    DB -. "outbox" .-> CDC
    CDC -- "LoanContractSigned" --> K
    K --> L6
    L6 --> L7
    L6 -- "ошибка после N retry" --> K
    CDC --- SR
```

### 5.3. Anti-Corruption Layer (мост к Camel и DWH)

```mermaid
flowchart LR
    CAMEL["Apache Camel ESB<br/>[Legacy]"]
    MSSQL[("SQL Server 2008 DWH<br/>[Legacy]")]
    subgraph ACL["Anti-Corruption Layer [Container: Java / Spring]"]
        A1["Camel Inbound Adapter<br/>[Component]<br/>JMS / HTTP"]
        A2["DWH CDC Adapter<br/>[Component]<br/>Debezium SQL Server"]
        A3["Translator<br/>[Component]<br/>легаси-модель -> доменное событие"]
        A4["Outbound Adapter<br/>[Component]<br/>доменное событие -> вызов Camel/DWH"]
        A5["Dedup and Ordering<br/>[Component]"]
        A6["Mapping Registry<br/>[Component]<br/>соответствие ID легаси и новых систем"]
    end
    K["Kafka<br/>legacy.* -> domain.*"]

    CAMEL --> A1
    MSSQL --> A2
    A1 --> A3
    A2 --> A3
    A3 --> A6
    A3 --> A5
    A5 --> K
    K --> A4
    A4 --> CAMEL
    A4 --> MSSQL
```

ACL изолирует новые домены от модели легаси: новые сервисы видят только доменные события
со схемами в Schema Registry. Когда интеграция переведена на события полностью,
соответствующий маршрут Camel и адаптер ACL удаляются.

## 6. Как меняются ключевые системы при масштабировании

| Система | Сейчас | Этап 1 (0-6 мес.) | Этап 2 (6-18 мес.) | Этап 3 (18-36 мес.) | Стратегия миграции |
| --- | --- | --- | --- | --- | --- |
| DWH SQL Server 2008 | OLTP + DWH + логика | Rehost в Yandex Cloud (VM), CDC в Kafka | Логика финтеха и ИИ вынесена в сервисы, история мигрирована в Lakehouse | Read-only архив, затем выключение | Rehost -> Retire |
| PowerBuilder (оператор) | Толстый клиент к DWH | Без изменений | Web-приложение оператора для пилотных клиник, работает через Patient Flow | 100% клиник на новом UI | Refactor / Retire |
| Camel ESB | Все интеграции | ACL, первые маршруты дублируются событиями | Критичные интеграции через события, Camel - только мост | Выведен из критического пути, затем выключен | Retain -> Retire |
| Power BI | Отчеты поверх DWH | Без изменений | Портал и Superset/DataLens для пилотных доменов, отчеты переносятся | Power BI выведен | Repurchase |
| ИИ-сервисы (Python) | Получают данные через ESB | Контейнеризация, Managed Kubernetes | Получение заявок через события, MLOps (MLflow, Feature Store) | GPU-автомасштабирование, монетизация ИИ через API | Replatform |
| Финтех (Go/Java) | Синхронно через ESB, логика в DWH | Пилот: события кредитов и платежей, outbox | Свои БД, вся логика из DWH перенесена | Real-time антифрод, потоковые витрины | Refactor |
| Аналитика | Пакетные отчеты в DWH (часы) | Lakehouse + первые data products пилотных доменов | Потоковые витрины (ClickHouse), портал самообслуживания | Доменная аналитика на потоках, near-real-time | Новое построение |
| Инфраструктура | On-premise | Landing zone в Yandex Cloud, IaC (Terraform), CI/CD | Managed-сервисы, 3 зоны доступности | Геораспределение для новых регионов, DR | - |

## 7. Подключение нового бизнес-направления и нового региона

**Новое направление (например, фармкомпания)** подключается без изменений в DWH:

1. Platform team выдает каталог в облаке, namespace в Kubernetes, топики `pharma.*`, шаблон
   data product (Terraform-модуль + шаблон репозитория dbt/Flink).
2. Домен описывает события в AsyncAPI, регистрирует схемы в Schema Registry.
3. Домен публикует события через outbox, подписывается на нужные чужие события
   (например, `StockDepleted`), не зная о внутреннем устройстве других систем.
4. Data Product Owner домена публикует data products в каталоге, метрики - в семантическом слое.
   Отчеты по новому направлению сразу доступны в портале с учетом прав.

**Новый регион**:

- отдельное облако/каталог в регионе, если этого требует локальное законодательство
  (данные граждан хранятся в стране);
- региональный кластер Kafka и Lakehouse, репликация в центральный контур только агрегатов
  и обезличенных данных (MirrorMaker 2 с фильтрацией);
- атрибут `region` в ABAC-политиках - пользователи региона видят свои данные,
  головной офис - консолидированные агрегаты.
