# Event Storming: целевая событийная архитектура "Будущее 2.0"

Результат сессии Event Storming уровня Process Modeling для ключевых сквозных процессов.
Каталог событий с контрактами - [events.md](events.md), агрегаты - [aggregates.md](aggregates.md).

## Легенда

```mermaid
flowchart LR
    A["Актор"]:::actor
    C["Команда"]:::cmd
    AG["Агрегат"]:::agg
    E["Доменное событие"]:::evt
    P["Политика<br/>(когда X, тогда Y)"]:::pol
    R["Модель чтения"]:::rm
    X["Внешняя система"]:::ext
    H["Hotspot<br/>(проблема / вопрос)"]:::hot
    A --> C --> AG --> E --> P
    E --> R

    classDef actor fill:#fff9c4,stroke:#c9b800,color:#000
    classDef cmd fill:#90caf9,stroke:#1565c0,color:#000
    classDef agg fill:#fff176,stroke:#f9a825,color:#000
    classDef evt fill:#ffb74d,stroke:#e65100,color:#000
    classDef pol fill:#ce93d8,stroke:#6a1b9a,color:#000
    classDef rm fill:#a5d6a7,stroke:#2e7d32,color:#000
    classDef ext fill:#f48fb1,stroke:#ad1457,color:#000
    classDef hot fill:#ef5350,stroke:#b71c1c,color:#fff
```

## Процесс 1. Пациентский поток и ИИ-диагностика

Контексты: Customer Identity, Patient Registry, Scheduling and Visits, Clinical Records, AI Diagnostics.

```mermaid
flowchart LR
    A1["Регистратор"]:::actor --> C1["Зарегистрировать<br/>пациента"]:::cmd --> G1["Patient<br/>[Patient Registry]"]:::agg --> E1["PatientRegistered<br/>Зарегистрирован<br/>новый пациент"]:::evt
    E1 --> P1["Когда пациент зарегистрирован,<br/>найти или создать клиента"]:::pol --> C2["Связать клиента"]:::cmd --> G2["Customer<br/>[Customer Identity]"]:::agg --> E2["CustomerCreated<br/>Создан клиент"]:::evt
    G2 --> E2b["ConsentGranted<br/>Получено согласие"]:::evt

    A2["Пациент / оператор"]:::actor --> C3["Записать на прием"]:::cmd --> G3["Appointment<br/>[Scheduling]"]:::agg --> E3["AppointmentBooked<br/>Пациент записан"]:::evt --> R1["Расписание врача"]:::rm

    A3["Врач"]:::actor --> C4["Начать / завершить визит"]:::cmd --> G4["Visit<br/>[Scheduling]"]:::agg --> E4["VisitCompleted<br/>Визит завершен"]:::evt
    G4 --> E5["StudyOrdered<br/>Назначено исследование"]:::evt
    E5 --> P2["Когда назначено исследование,<br/>создать исследование"]:::pol --> C5["Создать исследование"]:::cmd --> G5["DiagnosticStudy<br/>[Clinical Records]"]:::agg
    X1["Оборудование / PACS"]:::ext --> C6["Загрузить результаты"]:::cmd --> G5
    G5 --> E6["StudyCompleted<br/>Исследование проведено"]:::evt
    E6 --> P3["Когда исследование завершено<br/>и тип поддерживается ИИ,<br/>запросить анализ"]:::pol --> C7["Запросить ИИ-анализ"]:::cmd --> G6["AIAnalysisJob<br/>[AI Diagnostics]"]:::agg --> E7["AIAnalysisRequested"]:::evt
    E7 --> X2["Model Serving"]:::ext --> C8["Зафиксировать результат"]:::cmd --> G6
    G6 --> E8["AIStudyCompleted<br/>Пройдено исследование ИИ"]:::evt
    G6 --> E8f["AIAnalysisFailed"]:::evt
    G6 --> E9["AIUsageRecorded<br/>Учтено использование ИИ"]:::evt
    E8 --> P4["Когда ИИ завершил анализ,<br/>приложить заключение"]:::pol --> C9["Приложить заключение ИИ"]:::cmd --> G5
    G5 --> E10["DiagnosisConfirmed<br/>Диагноз подтвержден врачом"]:::evt
    E8f --> P5["Когда ИИ не справился,<br/>направить на ручной разбор"]:::pol --> R2["Очередь врача-диагноста"]:::rm
    H1["Hotspot: какие данные пациента<br/>можно передать в ИИ - только<br/>псевдонимизированный ID"]:::hot -.- E6

    classDef actor fill:#fff9c4,stroke:#c9b800,color:#000
    classDef cmd fill:#90caf9,stroke:#1565c0,color:#000
    classDef agg fill:#fff176,stroke:#f9a825,color:#000
    classDef evt fill:#ffb74d,stroke:#e65100,color:#000
    classDef pol fill:#ce93d8,stroke:#6a1b9a,color:#000
    classDef rm fill:#a5d6a7,stroke:#2e7d32,color:#000
    classDef ext fill:#f48fb1,stroke:#ad1457,color:#000
    classDef hot fill:#ef5350,stroke:#b71c1c,color:#fff
```

## Процесс 2. Оплата лечения, кредит и учет

Контексты: Medical Billing, Lending, Accounts and Payments, Finance and Accounting.

```mermaid
flowchart LR
    E4["VisitCompleted"]:::evt --> P1["Когда визит завершен<br/>или учтено использование ИИ,<br/>тарифицировать услуги"]:::pol
    E9["AIUsageRecorded"]:::evt --> P1
    P1 --> C1["Выставить счет"]:::cmd --> G1["Invoice<br/>[Medical Billing]"]:::agg --> E1["InvoiceIssued<br/>Выставлен счет"]:::evt
    E1 --> P2["Когда сумма счета больше порога<br/>и есть согласие,<br/>предложить рассрочку"]:::pol --> R1["Предложения клиенту<br/>в приложении"]:::rm

    A1["Пациент"]:::actor --> C2["Подать заявку на кредит"]:::cmd --> G2["LoanApplication<br/>[Lending]"]:::agg --> E2["LoanApplicationSubmitted"]:::evt
    E2 --> P3["Когда заявка подана,<br/>выполнить скоринг"]:::pol --> X1["БКИ, антифрод"]:::ext --> C3["Принять решение"]:::cmd --> G2
    G2 --> E3["LoanApplicationApproved"]:::evt
    G2 --> E3r["LoanApplicationRejected"]:::evt
    E3 --> A2["Пациент"]:::actor --> C4["Подписать договор"]:::cmd --> G3["LoanContract<br/>[Lending]"]:::agg --> E5["LoanContractSigned<br/>Создан кредитный договор"]:::evt
    E5 --> P4["Когда договор подписан,<br/>выдать кредит на оплату счета"]:::pol --> C5["Выдать кредит"]:::cmd --> G3 --> E6["LoanDisbursed"]:::evt
    E6 --> P5["Когда кредит выдан,<br/>перевести средства клинике"]:::pol --> C6["Провести платеж"]:::cmd
    A3["Пациент (оплата картой / СБП)"]:::actor --> C6
    C6 --> G4["Payment<br/>[Accounts and Payments]"]:::agg --> E7["PaymentCompleted"]:::evt
    G4 --> E7f["PaymentFailed"]:::evt
    E7 --> P6["Когда платеж прошел,<br/>погасить счет"]:::pol --> C7["Отметить оплату"]:::cmd --> G1 --> E8["InvoicePaid<br/>Счет оплачен"]:::evt
    E8 --> P7["Когда счет оплачен / кредит выдан,<br/>сделать проводки"]:::pol
    E6 --> P7
    P7 --> C8["Провести в главной книге"]:::cmd --> G5["LedgerJournal<br/>[Finance and Accounting]"]:::agg --> E9b["JournalEntryPosted"]:::evt
    E9b --> R2["Финансовая отчетность<br/>(потоковая витрина)"]:::rm
    G3 --> E10["LoanPaymentOverdue<br/>Просрочка платежа"]:::evt --> P8["Когда просрочка,<br/>уведомить и начислить пени"]:::pol
    H1["Hotspot: в переходный период<br/>счета также пишет DWH -<br/>единый источник через ACL"]:::hot -.- G1

    classDef actor fill:#fff9c4,stroke:#c9b800,color:#000
    classDef cmd fill:#90caf9,stroke:#1565c0,color:#000
    classDef agg fill:#fff176,stroke:#f9a825,color:#000
    classDef evt fill:#ffb74d,stroke:#e65100,color:#000
    classDef pol fill:#ce93d8,stroke:#6a1b9a,color:#000
    classDef rm fill:#a5d6a7,stroke:#2e7d32,color:#000
    classDef ext fill:#f48fb1,stroke:#ad1457,color:#000
    classDef hot fill:#ef5350,stroke:#b71c1c,color:#fff
```

## Процесс 3. Склад, поставки и оборудование

Контексты: Inventory, HR and Staffing, Pharma Supply, Device Telemetry.

```mermaid
flowchart LR
    E4["VisitCompleted"]:::evt --> P1["Когда визит завершен,<br/>списать расходники"]:::pol --> C1["Списать позицию"]:::cmd --> G1["StockItem<br/>[Inventory]"]:::agg
    G1 --> E1["StockDepleted<br/>Остаток ниже минимума"]:::evt --> P2["Когда остаток ниже минимума,<br/>заказать у поставщика"]:::pol --> C2["Разместить заказ"]:::cmd --> G2["PurchaseOrder<br/>[Inventory]"]:::agg --> E2["PurchaseOrderPlaced"]:::evt
    E2 --> X1["Фармкомпания"]:::ext --> C3["Отгрузить партию"]:::cmd --> G3["Shipment<br/>[Pharma Supply]"]:::agg --> E3["DrugShipmentDispatched"]:::evt
    E3 --> P3["Когда партия отгружена,<br/>ожидать приемку"]:::pol --> R1["Ожидаемые поставки"]:::rm
    A1["Кладовщик"]:::actor --> C4["Принять поставку"]:::cmd --> G3 --> E4b["DrugShipmentReceived"]:::evt --> P4["Пополнить остаток"]:::pol --> G1

    X2["Медоборудование<br/>(IoT)"]:::ext --> C5["Передать телеметрию"]:::cmd --> G4["Device<br/>[Device Telemetry]"]:::agg --> E5["DeviceAlertRaised"]:::evt
    E5 --> P5["Когда тревога критичная,<br/>вывести оборудование из расписания"]:::pol --> C6["Изменить статус оборудования"]:::cmd --> G5["Equipment<br/>[Inventory]"]:::agg --> E6["EquipmentStatusChanged"]:::evt
    E6 --> P6["Перенести записи<br/>на исправное оборудование"]:::pol --> R2["Расписание кабинетов"]:::rm

    A2["HR"]:::actor --> C7["Утвердить график смен"]:::cmd --> G6["ShiftSchedule<br/>[HR]"]:::agg --> E7["ShiftScheduled"]:::evt --> P7["Открыть слоты записи"]:::pol --> R3["Свободные слоты"]:::rm

    classDef actor fill:#fff9c4,stroke:#c9b800,color:#000
    classDef cmd fill:#90caf9,stroke:#1565c0,color:#000
    classDef agg fill:#fff176,stroke:#f9a825,color:#000
    classDef evt fill:#ffb74d,stroke:#e65100,color:#000
    classDef pol fill:#ce93d8,stroke:#6a1b9a,color:#000
    classDef rm fill:#a5d6a7,stroke:#2e7d32,color:#000
    classDef ext fill:#f48fb1,stroke:#ad1457,color:#000
    classDef hot fill:#ef5350,stroke:#b71c1c,color:#fff
```

## Издатели и подписчики

| Событие | Источник (контекст) | Подписчики |
| --- | --- | --- |
| CustomerCreated | Customer Identity and Consent | Patient Registry, Lending, Accounts and Payments, Data Products |
| ConsentGranted / ConsentRevoked | Customer Identity and Consent | Lending, Medical Billing, AI Diagnostics, Data Products and Access |
| **PatientRegistered** (Зарегистрирован новый пациент) | Patient Registry | Customer Identity, Scheduling and Visits, Medical Billing, Data Products |
| AppointmentBooked / AppointmentCancelled | Scheduling and Visits | Medical Billing (предоплата), Data Products |
| VisitCompleted | Scheduling and Visits | Medical Billing, Inventory, Data Products |
| StudyOrdered | Scheduling and Visits | Clinical Records |
| StudyCompleted | Clinical Records | AI Diagnostics, Scheduling and Visits |
| AIAnalysisRequested | AI Diagnostics | Data Products (метрики очереди) |
| **AIStudyCompleted** (Пройдено исследование ИИ) | AI Diagnostics | Clinical Records, Scheduling and Visits, Data Products |
| AIAnalysisFailed | AI Diagnostics | Clinical Records |
| AIUsageRecorded | AI Diagnostics | Medical Billing, Finance and Accounting, Data Products |
| DiagnosisConfirmed | Clinical Records | Scheduling and Visits (следующий визит), Data Products (только агрегаты) |
| InvoiceIssued | Medical Billing | Lending, Accounts and Payments, Finance and Accounting, Data Products |
| InvoicePaid / InvoiceOverdue | Medical Billing | Finance and Accounting, Scheduling and Visits, Data Products |
| LoanApplicationSubmitted / Approved / Rejected | Lending | Customer Identity (уведомления), Data Products |
| **LoanContractSigned** (Создан кредитный договор) | Lending | Accounts and Payments, Finance and Accounting, Data Products |
| LoanDisbursed | Lending | Accounts and Payments, Medical Billing, Finance and Accounting |
| LoanPaymentOverdue | Lending | Customer Identity (уведомления), Finance and Accounting, Data Products |
| PaymentCompleted / PaymentFailed | Accounts and Payments | Medical Billing, Lending, Finance and Accounting, Data Products |
| JournalEntryPosted, FinancialPeriodClosed | Finance and Accounting | Data Products |
| EmployeeHired / EmployeeTerminated, ShiftScheduled | HR and Staffing | Scheduling and Visits, Data Products |
| StockDepleted, PurchaseOrderPlaced, EquipmentStatusChanged | Inventory | Pharma Supply, Scheduling and Visits, Finance and Accounting, Data Products |
| DrugShipmentDispatched / Received | Pharma Supply | Inventory, Finance and Accounting |
| DeviceAlertRaised | Device Telemetry | Inventory, Data Products |
| AccessGranted / AccessRevoked | Data Products and Access | Аудит, Portal |
