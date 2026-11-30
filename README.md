# architecture-future_2_0

Проектная работа 11 спринта: трансформация IT-ландшафта компании "Будущее 2.0".

| Задание | Каталог | Что внутри |
| --- | --- | --- |
| 1. Модульная инфраструктура для нескольких сред | [Task1Advanced](Task1Advanced/README.md) | Terraform-модуль `vm` (ВМ + подключаемый диск + сеть) для Yandex Cloud, окружения dev / stage / prod со своими `.tfvars` |
| 2. CI/CD и удаленное хранение состояния | [Task2Advanced](Task2Advanced/README.md) | S3-backend (MinIO / Object Storage) с изоляцией сред и блокировкой, pipeline GitHub Actions: init -> plan -> apply с approval |
| 3. Целевая архитектура и риски | [Task3Advanced](Task3Advanced/README.md) | C4 (контекст, контейнеры, компоненты), карта рисков, план управления рисками |
| 4. Домены и интеграции | [Task4Advanced](Task4Advanced/README.md) | Bounded contexts, Event Storming, агрегаты, каталог событий, обоснование событийного подхода |
| 5. Технологический стек и стоимость | [Task5Advanced](Task5Advanced/README.md) | Расширенный техрадар (draw.io + таблицы), TCO на 3 года, роадмап Data Mesh |

Диаграммы в `.md` - Mermaid (отображаются на GitHub и GitLab), техрадар - draw.io.
