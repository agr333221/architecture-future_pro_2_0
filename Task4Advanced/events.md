# Каталог доменных событий

## 1. Общие правила

**Именование события**: `<Сущность><Глагол в прошедшем времени>` (PatientRegistered, LoanContractSigned).
Событие - свершившийся факт, неизменяемое, публикуется только владельцем агрегата.

**Топики**: `<домен>.<контекст>.<агрегат>.v<major>`, например `fintech.lending.loan-contract.v1`.
Все события одного агрегата - в одном топике с ключом = ID агрегата: порядок событий
по агрегату гарантирован партицией.

**Служебные топики**: `<топик>.retry.<n>` - повторные попытки с задержкой,
`<топик>.dlq` - сообщения, которые не удалось обработать (с причиной в заголовках).

**Формат**: Avro, схемы в Schema Registry, режим совместимости `BACKWARD`
(новые поля только с default, удаление и переименование - новая major-версия и новый топик
с периодом параллельной публикации).

**Конверт события** (заголовки в стиле CloudEvents + поля payload):

| Поле | Тип | Описание |
| --- | --- | --- |
| `event_id` | UUID | Уникальный ID события, ключ идемпотентности у потребителя |
| `event_type` | string | Имя события, например `LoanContractSigned` |
| `event_version` | int | Версия схемы события |
| `source` | string | Контекст-источник, например `fintech.lending` |
| `aggregate_id` | string | ID агрегата, ключ сообщения Kafka |
| `aggregate_version` | long | Порядковый номер изменения агрегата (обнаружение пропусков и устаревших событий) |
| `occurred_at` | timestamp (UTC) | Когда произошел факт |
| `correlation_id` | UUID | Сквозной ID бизнес-процесса (визит -> счет -> кредит -> платеж) |
| `causation_id` | UUID | ID события / команды, вызвавшей это событие |
| `tenant` | string | Юрлицо / подразделение |
| `region` | string | Регион данных (для локализации и ABAC) |
| `data_classification` | enum | `public`, `internal`, `pii`, `financial`, `restricted` |

**Гарантии**: at-least-once доставка (outbox + Debezium), идемпотентные потребители,
порядок в пределах агрегата. ПДн в событиях - минимально необходимые;
медицинское содержание в события не попадает никогда.

## 2. Каталог

Сокращения в колонке "Классиф.": PII - персональные данные, FIN - финансовые данные, INT - внутренние.

### Customer Identity and Consent

| Событие | Семантика | Минимальный контракт (payload) | Топик | Классиф. |
| --- | --- | --- | --- | --- |
| CustomerCreated | Создан единый клиент (пациент и/или клиент банка) | `customer_id`, `customer_type` (person/legal), `full_name_hash`, `birth_date`, `region`, `channel` | `corp.customer.customer.v1` | PII |
| CustomerVerified | Личность клиента подтверждена (ЕСИА, офис) | `customer_id`, `verification_method`, `verified_at` | `corp.customer.customer.v1` | PII |
| ConsentGranted | Клиент дал согласие на обработку / передачу данных | `consent_id`, `customer_id`, `purpose` (treatment, lending_offer, analytics, ai_processing), `valid_until` | `corp.customer.consent.v1` | PII |
| ConsentRevoked | Согласие отозвано, потребители обязаны прекратить обработку по цели | `consent_id`, `customer_id`, `purpose`, `revoked_at` | `corp.customer.consent.v1` | PII |

### Patient Registry

| Событие | Семантика | Минимальный контракт | Топик | Классиф. |
| --- | --- | --- | --- | --- |
| PatientRegistered | Зарегистрирован новый пациент в клинике | `patient_id`, `customer_id`, `clinic_id`, `registered_at`, `insurance_type` (oms, dms, self) | `clinics.registry.patient.v1` | PII |
| PatientInsuranceUpdated | Изменен полис / страховщик | `patient_id`, `insurance_type`, `insurer_id`, `valid_until` | `clinics.registry.patient.v1` | PII |

### Scheduling and Visits

| Событие | Семантика | Минимальный контракт | Топик | Классиф. |
| --- | --- | --- | --- | --- |
| AppointmentBooked | Пациент записан на прием | `appointment_id`, `patient_id`, `clinic_id`, `doctor_id`, `service_code`, `slot_start`, `channel` | `clinics.scheduling.appointment.v1` | INT |
| AppointmentCancelled | Запись отменена | `appointment_id`, `reason` (patient, clinic, equipment), `cancelled_at` | `clinics.scheduling.appointment.v1` | INT |
| VisitStarted | Пациент пришел на прием | `visit_id`, `appointment_id`, `patient_id`, `started_at` | `clinics.scheduling.visit.v1` | INT |
| VisitCompleted | Прием завершен, оказаны услуги | `visit_id`, `patient_id`, `clinic_id`, `doctor_id`, `services[]` (`service_code`, `qty`), `consumables[]`, `completed_at` | `clinics.scheduling.visit.v1` | INT |
| StudyOrdered | Врач назначил диагностическое исследование | `study_order_id`, `visit_id`, `patient_id`, `study_type` (CT, MRI, XRAY, LAB...), `priority` | `clinics.scheduling.study-order.v1` | INT |

### Clinical Records (защищенный контур, наружу - только факты)

| Событие | Семантика | Минимальный контракт | Топик | Классиф. |
| --- | --- | --- | --- | --- |
| StudyCompleted | Исследование проведено, результаты загружены | `study_id`, `study_order_id`, `pseudo_patient_id`, `study_type`, `modality`, `result_ref` (ссылка для защищенного API), `completed_at` | `medical.records.study.v1` | INT (без медданных) |
| DiagnosisConfirmed | Врач подтвердил заключение по исследованию | `study_id`, `visit_id`, `confirmed_by`, `ai_assisted` (bool), `confirmed_at` (без кода диагноза) | `medical.records.study.v1` | INT |

### AI Diagnostics

| Событие | Семантика | Минимальный контракт | Топик | Классиф. |
| --- | --- | --- | --- | --- |
| AIAnalysisRequested | Создано задание на анализ исследования моделью | `job_id`, `study_id`, `study_type`, `model_id`, `requested_at` | `ai.diagnostics.analysis-job.v1` | INT |
| AIStudyCompleted | Пройдено исследование ИИ, заключение готово | `job_id`, `study_id`, `model_id`, `model_version`, `confidence`, `conclusion_ref`, `processing_ms`, `completed_at` | `ai.diagnostics.analysis-job.v1` | INT |
| AIAnalysisFailed | Модель не смогла обработать исследование | `job_id`, `study_id`, `error_code`, `retryable` | `ai.diagnostics.analysis-job.v1` | INT |
| AIUsageRecorded | Учтено использование ИИ для тарификации | `usage_id`, `job_id`, `tenant` (клиника / внешний клиент), `service_code`, `units` | `ai.diagnostics.usage.v1` | FIN |
| ModelVersionApproved | Версия модели допущена к использованию для типа исследования | `model_id`, `model_version`, `study_type`, `validation_report_ref`, `approved_by`, `approved_at` | `ai.diagnostics.model.v1` | INT |

### Medical Billing

| Событие | Семантика | Минимальный контракт | Топик | Классиф. |
| --- | --- | --- | --- | --- |
| InvoiceIssued | Выставлен счет за услуги | `invoice_id`, `customer_id`, `payer_type` (patient, insurer, partner), `amount`, `currency`, `due_date`, `source_refs[]` (visit_id, usage_id) | `fintech.billing.invoice.v1` | FIN |
| InvoicePaid | Счет оплачен полностью | `invoice_id`, `payment_ids[]`, `paid_amount`, `paid_at` | `fintech.billing.invoice.v1` | FIN |
| InvoiceOverdue | Срок оплаты счета истек | `invoice_id`, `customer_id`, `outstanding_amount`, `days_overdue` | `fintech.billing.invoice.v1` | FIN |

### Lending

| Событие | Семантика | Минимальный контракт | Топик | Классиф. |
| --- | --- | --- | --- | --- |
| LoanApplicationSubmitted | Подана заявка на кредит | `application_id`, `customer_id`, `product_code`, `amount`, `term_months`, `purpose` (treatment, general), `invoice_id?` | `fintech.lending.loan-application.v1` | FIN, PII |
| LoanApplicationApproved | Заявка одобрена | `application_id`, `approved_amount`, `rate`, `term_months`, `offer_valid_until` | `fintech.lending.loan-application.v1` | FIN |
| LoanApplicationRejected | Заявка отклонена | `application_id`, `reason_code` | `fintech.lending.loan-application.v1` | FIN |
| LoanContractSigned | Создан кредитный договор (подписан клиентом) | `contract_id`, `application_id`, `customer_id`, `principal`, `rate`, `term_months`, `schedule_ref`, `signed_at` | `fintech.lending.loan-contract.v1` | FIN, PII |
| LoanDisbursed | Кредит выдан | `contract_id`, `amount`, `target_account` (маскирован) или `invoice_id`, `disbursed_at` | `fintech.lending.loan-contract.v1` | FIN |
| LoanPaymentOverdue | Платеж по графику просрочен | `contract_id`, `installment_no`, `overdue_amount`, `days_overdue` | `fintech.lending.loan-contract.v1` | FIN |

### Accounts and Payments

| Событие | Семантика | Минимальный контракт | Топик | Классиф. |
| --- | --- | --- | --- | --- |
| BankAccountOpened | Открыт банковский счет | `account_id`, `customer_id`, `account_type`, `currency`, `opened_at` | `fintech.payments.account.v1` | FIN, PII |
| PaymentCompleted | Платеж проведен | `payment_id`, `payer_account` (маскирован), `payee_ref`, `amount`, `currency`, `method` (card, sbp, loan), `purpose_ref` (invoice_id), `completed_at` | `fintech.payments.payment.v1` | FIN |
| PaymentFailed | Платеж отклонен | `payment_id`, `purpose_ref`, `reason_code` | `fintech.payments.payment.v1` | FIN |

### Finance and Accounting

| Событие | Семантика | Минимальный контракт | Топик | Классиф. |
| --- | --- | --- | --- | --- |
| JournalEntryPosted | Проводка отражена в главной книге | `entry_id`, `legal_entity`, `debit_account`, `credit_account`, `amount`, `currency`, `source_event_id`, `posting_date` | `corp.finance.journal.v1` | FIN |
| FinancialPeriodClosed | Отчетный период закрыт | `period_id`, `legal_entity`, `period_start`, `period_end`, `closed_at` | `corp.finance.period.v1` | FIN |

### HR and Staffing

| Событие | Семантика | Минимальный контракт | Топик | Классиф. |
| --- | --- | --- | --- | --- |
| EmployeeHired | Принят сотрудник | `employee_id`, `position_code`, `clinic_id`, `hired_at` | `corp.hr.employee.v1` | PII |
| EmployeeTerminated | Сотрудник уволен | `employee_id`, `terminated_at` | `corp.hr.employee.v1` | PII |
| ShiftScheduled | Утвержден график смен | `schedule_id`, `employee_id`, `clinic_id`, `shifts[]` (`start`, `end`, `room_id`) | `corp.hr.shift-schedule.v1` | INT |

### Inventory, Pharma Supply, Device Telemetry

| Событие | Семантика | Минимальный контракт | Топик | Классиф. |
| --- | --- | --- | --- | --- |
| StockDepleted | Остаток позиции ниже минимального | `item_id`, `clinic_id`, `on_hand`, `min_level` | `clinics.inventory.stock-item.v1` | INT |
| PurchaseOrderPlaced | Размещен заказ поставщику | `po_id`, `supplier_id`, `lines[]` (`item_id`, `qty`), `expected_date` | `clinics.inventory.purchase-order.v1` | INT |
| EquipmentStatusChanged | Изменен статус оборудования | `equipment_id`, `clinic_id`, `status` (active, maintenance, broken), `reason` | `clinics.inventory.equipment.v1` | INT |
| DrugShipmentDispatched | Фармкомпания отгрузила партию | `shipment_id`, `po_id`, `lines[]` (`drug_code`, `batch`, `qty`, `expiry_date`) | `pharma.supply.shipment.v1` | INT |
| DrugShipmentReceived | Партия принята на складе клиники | `shipment_id`, `clinic_id`, `received_lines[]` | `pharma.supply.shipment.v1` | INT |
| DeviceAlertRaised | Оборудование сообщило о неисправности | `device_id`, `equipment_id`, `severity`, `metric`, `value`, `raised_at` | `devices.telemetry.alert.v1` | INT |

### Data Products and Access

| Событие | Семантика | Минимальный контракт | Топик | Классиф. |
| --- | --- | --- | --- | --- |
| DataProductPublished | Опубликована новая версия data product | `data_product_id`, `domain`, `version`, `owner`, `sla_freshness`, `schema_ref` | `platform.data.product.v1` | INT |
| AccessGranted / AccessRevoked | Выдан / отозван доступ к data product или отчету | `grant_id`, `user_id`, `data_product_id`, `access_level`, `valid_until` | `platform.data.access.v1` | INT |

## 3. Пример контракта: LoanContractSigned (Avro)

```json
{
  "type": "record",
  "name": "LoanContractSigned",
  "namespace": "ru.future20.fintech.lending.v1",
  "fields": [
    {"name": "event_id", "type": {"type": "string", "logicalType": "uuid"}},
    {"name": "event_version", "type": "int", "default": 1},
    {"name": "occurred_at", "type": {"type": "long", "logicalType": "timestamp-millis"}},
    {"name": "correlation_id", "type": {"type": "string", "logicalType": "uuid"}},
    {"name": "aggregate_version", "type": "long"},
    {"name": "region", "type": "string"},
    {"name": "contract_id", "type": "string"},
    {"name": "application_id", "type": "string"},
    {"name": "customer_id", "type": "string"},
    {"name": "principal", "type": {"type": "bytes", "logicalType": "decimal", "precision": 18, "scale": 2}},
    {"name": "currency", "type": "string", "default": "RUB"},
    {"name": "rate", "type": {"type": "bytes", "logicalType": "decimal", "precision": 6, "scale": 3}},
    {"name": "term_months", "type": "int"},
    {"name": "schedule_ref", "type": "string"},
    {"name": "signed_at", "type": {"type": "long", "logicalType": "timestamp-millis"}},
    {"name": "invoice_id", "type": ["null", "string"], "default": null}
  ]
}
```

## 4. Пример контракта: PatientRegistered (Avro)

```json
{
  "type": "record",
  "name": "PatientRegistered",
  "namespace": "ru.future20.clinics.registry.v1",
  "fields": [
    {"name": "event_id", "type": {"type": "string", "logicalType": "uuid"}},
    {"name": "event_version", "type": "int", "default": 1},
    {"name": "occurred_at", "type": {"type": "long", "logicalType": "timestamp-millis"}},
    {"name": "aggregate_version", "type": "long"},
    {"name": "region", "type": "string"},
    {"name": "patient_id", "type": "string"},
    {"name": "customer_id", "type": "string"},
    {"name": "clinic_id", "type": "string"},
    {"name": "insurance_type", "type": {"type": "enum", "name": "InsuranceType", "symbols": ["OMS", "DMS", "SELF"]}},
    {"name": "registered_at", "type": {"type": "long", "logicalType": "timestamp-millis"}}
  ]
}
```
