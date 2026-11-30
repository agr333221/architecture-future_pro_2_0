# Ключевые агрегаты

Принципы проектирования:

- агрегат - граница транзакционной согласованности: одна транзакция изменяет один агрегат;
- согласованность между агрегатами и контекстами - конечная (eventual), через события;
- ссылки на другие агрегаты - только по ID, без вложения чужих сущностей;
- событие публикуется в той же транзакции, что и изменение агрегата (запись в outbox);
- у каждого агрегата есть `version` (оптимистическая блокировка, `aggregate_version` в событиях).

Формат ключей: префикс типа + ULID (сортируемый по времени), например `PAT-01HZX...`.
В разных регионах ключи не конфликтуют, ULID генерируется сервисом без обращения к БД.

## Customer Identity and Consent

| Агрегат | Корень и состав (граница) | Инварианты | Ключ | Жизненный цикл | События |
| --- | --- | --- | --- | --- | --- |
| **Customer** | Customer (ФИО, дата рождения, документы, контакты, регион); внутри: Identifiers (СНИЛС, паспорт - хранятся зашифрованно) | Один Customer на один подтвержденный документ (дедупликация по хэшу документа); регион определяет место хранения данных; удаление - только обезличивание с сохранением ID | `CUS-<ULID>` | created -> verified -> (blocked) -> anonymized | CustomerCreated, CustomerVerified |
| **Consent** | Consent (customer_id, цель, канал, срок, версия текста согласия) | Нельзя выдать согласие без verified клиента для целей lending_offer и ai_processing; отзыв действует немедленно; одна активная запись на пару (клиент, цель) | `CNS-<ULID>` | granted -> revoked / expired | ConsentGranted, ConsentRevoked |

## Patient Registry

| Агрегат | Корень и состав | Инварианты | Ключ | Жизненный цикл | События |
| --- | --- | --- | --- | --- | --- |
| **Patient** | Patient (customer_id, клиника прикрепления, полисы ОМС/ДМС) | Ровно один Patient на Customer в рамках юрлица клиник; активный полис ОМС не более одного; без согласия на лечение (treatment) нельзя записать на прием | `PAT-<ULID>` | registered -> active -> archived | PatientRegistered, PatientInsuranceUpdated |

## Scheduling and Visits

| Агрегат | Корень и состав | Инварианты | Ключ | Жизненный цикл | События |
| --- | --- | --- | --- | --- | --- |
| **Appointment** | Appointment (patient_id, doctor_id, room_id, slot, service_code) | Слот врача и кабинета не может быть занят двумя записями (уникальность doctor_id + slot); запись только в открытый слот смены; отмена не позже начала слота | `APT-<ULID>` | booked -> confirmed -> (cancelled / no_show) -> fulfilled | AppointmentBooked, AppointmentCancelled |
| **Visit** | Visit (appointment_id, оказанные услуги, расходники, направления StudyOrder) | Визит завершается только после фиксации хотя бы одной услуги; после completed услуги не изменяются (только корректирующий визит); направление привязано к визиту | `VIS-<ULID>`, `SOR-<ULID>` для направления | started -> completed / aborted | VisitStarted, VisitCompleted, StudyOrdered |

## Clinical Records (защищенный контур)

| Агрегат | Корень и состав | Инварианты | Ключ | Жизненный цикл | События |
| --- | --- | --- | --- | --- | --- |
| **MedicalRecord** | MedicalRecord (patient_id, записи осмотров, диагнозы, аллергии) | Записи только добавляются (append-only), исправление - новой записью со ссылкой; доступ только лечащим врачам с аудитом каждого чтения | `MR-<ULID>` | open -> archived | - (наружу не публикуется) |
| **DiagnosticStudy** | DiagnosticStudy (study_order_id, тип, модальность, ссылки на DICOM, заключение врача, заключение ИИ) | Исследование создается только по направлению; статус completed только при наличии результатов; финальное заключение подписывает врач (ИИ - только вспомогательное); после подтверждения заключение неизменно | `STD-<ULID>` | ordered -> in_progress -> completed -> ai_attached -> confirmed | StudyCompleted, DiagnosisConfirmed |

## AI Diagnostics

| Агрегат | Корень и состав | Инварианты | Ключ | Жизненный цикл | События |
| --- | --- | --- | --- | --- | --- |
| **AIAnalysisJob** | AIAnalysisJob (study_id, model_id, model_version, попытки, результат) | Один активный job на (study_id, model_id); модель должна быть в статусе approved для типа исследования; не более N попыток, затем failed; анализ только при активном согласии ai_processing | `AIJ-<ULID>` | requested -> running -> completed / failed | AIAnalysisRequested, AIStudyCompleted, AIAnalysisFailed, AIUsageRecorded |
| **ModelVersion** | ModelVersion (модель, версия, метрики валидации, регистрационное удостоверение) | В продуктиве для типа исследования - одна approved-версия; смена версии только после валидации | `MDL-<name>-<semver>` | draft -> validated -> approved -> retired | ModelVersionApproved |

## Medical Billing

| Агрегат | Корень и состав | Инварианты | Ключ | Жизненный цикл | События |
| --- | --- | --- | --- | --- | --- |
| **Invoice** | Invoice (customer_id, плательщик, строки услуг, суммы, оплаты) | Сумма счета = сумма строк по прейскуранту на дату услуги; оплаченная сумма не больше суммы счета; строка услуги (visit_id + service_code) не может попасть в два счета; выставленный счет не редактируется - только корректировочный счет | `INV-<ULID>` | draft -> issued -> partially_paid -> paid / overdue / cancelled | InvoiceIssued, InvoicePaid, InvoiceOverdue |
| **PriceList** | PriceList (тарифы услуг и ИИ по клинике/региону, период действия) | Периоды действия не пересекаются | `PRL-<clinic>-<date>` | draft -> active -> archived | - |

## Lending

| Агрегат | Корень и состав | Инварианты | Ключ | Жизненный цикл | События |
| --- | --- | --- | --- | --- | --- |
| **LoanApplication** | LoanApplication (customer_id, продукт, сумма, срок, результат скоринга) | Одна активная заявка на (клиент, продукт); сумма в пределах лимитов продукта; решение только после скоринга; заявка на лечение ссылается на выставленный счет и не превышает его | `LAP-<ULID>` | submitted -> scoring -> approved / rejected -> expired | LoanApplicationSubmitted, LoanApplicationApproved, LoanApplicationRejected |
| **LoanContract** | LoanContract (условия, график платежей, остаток долга, просрочки) | Договор создается только из approved-заявки в срок действия оферты; сумма выдачи = principal; остаток долга >= 0; график неизменен без допсоглашения; ставка не выше предельной ПСК ЦБ | `LCT-<ULID>` | signed -> disbursed -> active -> (overdue) -> closed | LoanContractSigned, LoanDisbursed, LoanPaymentOverdue |

## Accounts and Payments

| Агрегат | Корень и состав | Инварианты | Ключ | Жизненный цикл | События |
| --- | --- | --- | --- | --- | --- |
| **BankAccount** | BankAccount (customer_id, валюта, остаток, блокировки) | Остаток не уходит в минус (кроме овердрафта по договору); операции по заблокированному счету запрещены | `ACC-<ULID>` (+ номер счета по ЦБ) | opened -> active -> (blocked) -> closed | BankAccountOpened |
| **Payment** | Payment (плательщик, получатель, сумма, метод, purpose_ref, idempotency_key) | Один платеж на idempotency_key (повторная команда не списывает дважды); сумма > 0; статус меняется только вперед | `PAY-<ULID>` | created -> processing -> completed / failed | PaymentCompleted, PaymentFailed |

## Finance and Accounting

| Агрегат | Корень и состав | Инварианты | Ключ | Жизненный цикл | События |
| --- | --- | --- | --- | --- | --- |
| **LedgerJournal** | Журнал проводок юрлица за период | Дебет = кредит в каждой проводке; проводка в закрытый период запрещена; одно исходное событие -> одна проводка (source_event_id уникален) | `JRN-<legal_entity>-<period>`, проводка `JE-<ULID>` | open -> closed | JournalEntryPosted |
| **FinancialPeriod** | Период юрлица | Закрытие только после сверки всех подсистем; переоткрытие - только с аудитом | `FP-<legal_entity>-<yyyymm>` | open -> closing -> closed | FinancialPeriodClosed |

## HR and Staffing, Inventory, новые домены

| Агрегат | Корень и состав | Инварианты | Ключ | Жизненный цикл | События |
| --- | --- | --- | --- | --- | --- |
| **Employee** | Сотрудник, должность, сертификаты | Врач допускается к приему только с действующим сертификатом | `EMP-<ULID>` | hired -> active -> terminated | EmployeeHired, EmployeeTerminated |
| **ShiftSchedule** | График смен сотрудника на период | Смены не пересекаются; не превышают нормы рабочего времени | `SHS-<ULID>` | draft -> approved | ShiftScheduled |
| **StockItem** | Остаток позиции на складе клиники | Остаток >= 0; списание препаратов только из непросроченных партий (FEFO) | `STK-<clinic>-<item>` | - | StockDepleted |
| **PurchaseOrder** | Заказ поставщику | Сумма в пределах бюджета клиники; изменение после отправки запрещено | `PO-<ULID>` | draft -> placed -> received / cancelled | PurchaseOrderPlaced |
| **Equipment** | Единица оборудования | Оборудование в статусе broken / maintenance не может быть в расписании | `EQP-<ULID>` | active <-> maintenance, broken -> decommissioned | EquipmentStatusChanged |
| **Shipment** (Pharma) | Партия поставки | Каждая строка с номером партии и сроком годности | `SHP-<ULID>` | dispatched -> received | DrugShipmentDispatched, DrugShipmentReceived |
| **Device** (Telemetry) | Устройство и его последние показатели | Тревога критичного уровня порождает событие не чаще 1 раза в N минут (дедупликация) | `DEV-<serial>` | registered -> online <-> offline | DeviceAlertRaised |
