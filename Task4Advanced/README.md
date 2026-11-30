# Задание 4. Моделирование домена и интеграций

| Файл | Содержание |
| --- | --- |
| [bounded-contexts.md](bounded-contexts.md) | Домены (core / supporting / generic), 14 bounded contexts с языком, агрегатами и событиями, context map (OHS/PL, Customer-Supplier, Conformist, ACL), правила взаимодействия |
| [event-storming.md](event-storming.md) | Event Storming трех сквозных процессов (пациентский поток и ИИ; оплата, кредит и учет; склад, поставки и оборудование) + матрица издателей и подписчиков |
| [aggregates.md](aggregates.md) | Агрегаты: границы, инварианты, ключи, жизненный цикл, публикуемые события |
| [events.md](events.md) | Каталог доменных событий: конверт, правила именования и версионирования, топики, семантика, минимальный контракт, классификация данных, примеры Avro-схем |
| [justification.md](justification.md) | Обоснование событийного подхода по сравнению с Camel ESB и DWH: гибкость, масштабируемость, скорость реакции, цена решения, переходный период, метрики |

Диаграммы - Mermaid в `.md` (PNG можно получить через https://mermaid.live).

Примеры событий из задания и где они описаны:

| Событие из задания | Имя события | Источник | Подписчики |
| --- | --- | --- | --- |
| Создан кредитный договор | `LoanContractSigned` | Lending | Accounts and Payments, Finance and Accounting, Data Products |
| Зарегистрирован новый пациент | `PatientRegistered` | Patient Registry | Customer Identity, Scheduling and Visits, Medical Billing, Data Products |
| Пройдено исследование ИИ | `AIStudyCompleted` | AI Diagnostics | Clinical Records, Scheduling and Visits, Data Products |
