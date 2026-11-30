# Домены и bounded contexts "Будущее 2.0"

## 1. Предметные области (DDD)

| Домен | Тип | Подразделение | Bounded contexts |
| --- | --- | --- | --- |
| Клиники и пациентский поток | Core | Клиники | Patient Registry, Scheduling and Visits, Inventory |
| Медицинские данные | Core (защищенный контур) | Клиники | Clinical Records |
| ИИ-диагностика | Core | Компания ИИ-сервисов | AI Diagnostics |
| Финтех / банк | Core | Финтех-компания | Accounts and Payments, Lending, Medical Billing |
| Корпоративные функции | Supporting | Головной офис | Finance and Accounting, HR and Staffing |
| Клиент и согласия | Generic / Supporting | Головной офис | Customer Identity and Consent |
| Данные и аналитика | Supporting (платформа) | Головной офис / Platform | Data Products and Access |
| Будущие направления | Core (новые) | Партнеры, дочерние компании | Pharma Supply, Device Telemetry |

## 2. Bounded contexts

| Контекст | Ответственность | Язык контекста (ключевые термины) | Ключевые агрегаты | Публикует | Владелец |
| --- | --- | --- | --- | --- | --- |
| **Customer Identity and Consent** | Единый клиент (пациент = клиент банка), идентификация, согласия на обработку ПДн | Клиент, согласие, канал, верификация | Customer, Consent | CustomerCreated, CustomerVerified, ConsentGranted, ConsentRevoked | Головной офис |
| **Patient Registry** | Регистрация пациента в клинике, медицинская страховка, прикрепление | Пациент, полис, прикрепление | Patient | PatientRegistered, PatientInsuranceUpdated | Клиники |
| **Scheduling and Visits** | Расписание врачей, запись, визит, направление на исследование | Слот, запись, визит, направление | Appointment, Visit | AppointmentBooked, AppointmentCancelled, VisitStarted, VisitCompleted, StudyOrdered | Клиники |
| **Clinical Records** | Медкарта, история болезни, результаты исследований, снимки. Изолированный контур | Медкарта, запись осмотра, исследование, снимок, заключение | MedicalRecord, DiagnosticStudy | StudyCompleted, DiagnosisConfirmed (только факты, без медицинского содержания) | Клиники (мед. блок) |
| **AI Diagnostics** | Анализ исследований моделями ИИ, учет использования ИИ (монетизация) | Задание анализа, модель, версия модели, уверенность | AIAnalysisJob, ModelVersion | AIAnalysisRequested, AIStudyCompleted, AIAnalysisFailed, AIUsageRecorded | Компания ИИ |
| **Medical Billing** | Тарификация услуг клиники и ИИ, счета пациентам и страховым | Услуга, тариф, счет, плательщик | Invoice, PriceList | InvoiceIssued, InvoicePaid, InvoiceOverdue | Финтех |
| **Accounts and Payments** | Банковские счета, платежи, СБП | Счет, платеж, проводка, остаток | BankAccount, Payment | BankAccountOpened, PaymentCompleted, PaymentFailed | Финтех |
| **Lending** | Заявки на кредит (в т.ч. на лечение), скоринг, договоры, график платежей | Заявка, скоринг, договор, график, просрочка | LoanApplication, LoanContract | LoanApplicationSubmitted, LoanApplicationApproved, LoanApplicationRejected, LoanContractSigned, LoanDisbursed, LoanPaymentOverdue | Финтех |
| **Finance and Accounting** | Главная книга, консолидация юрлиц, управленческая и регуляторная отчетность | Проводка, период, юрлицо, консолидация | LedgerJournal, FinancialPeriod | JournalEntryPosted, FinancialPeriodClosed | Головной офис |
| **HR and Staffing** | Сотрудники, должности, графики, квалификация врачей | Сотрудник, ставка, смена, сертификат | Employee, ShiftSchedule | EmployeeHired, EmployeeTerminated, ShiftScheduled | Головной офис |
| **Inventory** | Склад клиник, оборудование, расходники, закупки | Позиция, остаток, заказ поставщику, оборудование | StockItem, PurchaseOrder, Equipment | StockReserved, StockDepleted, PurchaseOrderPlaced, EquipmentStatusChanged | Клиники |
| **Data Products and Access** | Каталог data products, заявки на доступ, политики, портал | Data product, владелец, SLA, политика, уровень доступа | DataProduct, AccessGrant | DataProductPublished, AccessGranted, AccessRevoked | Data Platform |
| **Pharma Supply** (год 2-3) | Каталог препаратов, поставки от фармкомпаний | Препарат, партия, поставка | Shipment, Drug | DrugShipmentDispatched, DrugShipmentReceived | Новое направление |
| **Device Telemetry** (год 2-3) | Телеметрия и статус медоборудования собственного производства | Устройство, метрика, тревога | Device | DeviceAlertRaised, DeviceMaintenanceRequired | Новое направление |

## 3. Context map

Обозначения связей:
**OHS/PL** - Open Host Service / Published Language (публикация событий по схеме в Schema Registry);
**CS** - Customer-Supplier; **CF** - Conformist; **ACL** - Anti-Corruption Layer.

```mermaid
flowchart LR
    subgraph Clinics["Домен Клиники"]
        PR["Patient Registry"]
        SV["Scheduling and Visits"]
        INV["Inventory"]
    end
    subgraph Med["Защищенный контур"]
        CR["Clinical Records"]
    end
    subgraph AI["Домен ИИ"]
        AID["AI Diagnostics"]
    end
    subgraph Fin["Домен Финтех"]
        MB["Medical Billing"]
        AP["Accounts and Payments"]
        LN["Lending"]
    end
    subgraph HQ["Головной офис"]
        CIC["Customer Identity and Consent"]
        FA["Finance and Accounting"]
        HR["HR and Staffing"]
        DPA["Data Products and Access"]
    end
    subgraph New["Новые направления"]
        PH["Pharma Supply"]
        DT["Device Telemetry"]
    end
    subgraph Legacy["Легаси (до вывода)"]
        DWH[("SQL Server DWH")]
        ESB["Camel ESB"]
    end

    CIC -- "OHS/PL: CustomerCreated, ConsentGranted" --> PR
    CIC -- "OHS/PL" --> LN
    CIC -- "OHS/PL" --> AP
    PR -- "OHS/PL: PatientRegistered" --> SV
    SV -- "CS: StudyOrdered" --> CR
    CR -- "CS: StudyCompleted (ссылка)" --> AID
    AID -- "CS: AIStudyCompleted" --> CR
    SV -- "OHS/PL: VisitCompleted" --> MB
    AID -- "OHS/PL: AIUsageRecorded" --> MB
    MB -- "CS: InvoiceIssued" --> LN
    MB -- "CS: InvoiceIssued" --> AP
    AP -- "OHS/PL: PaymentCompleted" --> MB
    LN -- "CS: LoanDisbursed" --> AP
    MB -- "OHS/PL" --> FA
    AP -- "OHS/PL" --> FA
    LN -- "OHS/PL" --> FA
    HR -- "OHS/PL: ShiftScheduled" --> SV
    SV -- "OHS/PL: VisitCompleted" --> INV
    PH -- "CF: DrugShipmentDispatched" --> INV
    DT -- "OHS/PL: DeviceAlertRaised" --> INV
    DWH -- "ACL" --> FA
    ESB -- "ACL" --> MB
    PR -. "события" .-> DPA
    SV -. "события" .-> DPA
    MB -. "события" .-> DPA
    LN -. "события" .-> DPA
    FA -. "события" .-> DPA
```

## 4. Правила взаимодействия контекстов

1. Между контекстами разных доменов - только асинхронные события через Kafka
   (Published Language: схемы Avro в Schema Registry). Синхронные запросы допустимы
   внутри домена и для пользовательских запросов через API Gateway.
2. Каждый контекст владеет своими данными (своя БД), чужие данные - только локальные проекции,
   построенные из событий.
3. Clinical Records не публикует медицинское содержание: события содержат ID, тип исследования,
   статус и ссылку; получить сами данные можно только по защищенному API с проверкой права
   (AI Diagnostics - через mTLS и псевдонимизированный ID).
4. Легаси (DWH, Camel) взаимодействуют с новыми контекстами только через Anti-Corruption Layer,
   новые контексты не зависят от модели легаси.
5. Data Products and Access - подписчик событий всех контекстов (кроме Clinical Records),
   строит аналитические data products; обратной зависимости нет.
6. Новый контекст (Pharma, Device Telemetry) подключается как новый издатель и подписчик
   топиков, без изменения существующих контекстов.
