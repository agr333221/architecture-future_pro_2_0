# Задание 2. Интеграция с CI/CD и удаленным хранением состояния

Terraform-код из задания 1 (модуль `vm` + окружения `dev` / `stage` / `prod`) переведен
на удаленное состояние в S3-совместимом хранилище, а развертывание автоматизировано
pipeline-ом GitHub Actions: `init` -> `plan` -> `apply` по кнопке с approval.

## Структура

```
Task2Advanced/
  .github/workflows/terraform.yml   pipeline GitHub Actions (lint -> plan -> apply)
  ci/terraformrc                    CLI-конфиг Terraform: зеркало провайдеров Yandex Cloud
  scripts/tf.sh                     единая точка запуска init/validate/plan/apply (CI и локально)
  scripts/yc-bootstrap.sh           разовая подготовка Yandex Cloud: бакет state, SA и ключ среды
  minio/
    docker-compose.yml              локальный MinIO для state
    init.sh                         бакеты, версионирование, пользователи и политики по средам
    .env.example                    шаблон паролей (сам .env в git не попадает)
  terraform/
    modules/vm/                     модуль из задания 1 (без изменений)
    envs/
      dev/    backend.tf  dev.s3.tfbackend    dev.tfvars    main.tf variables.tf outputs.tf versions.tf
      stage/  backend.tf  stage.s3.tfbackend  stage.tfvars  ...
      prod/   backend.tf  prod.s3.tfbackend   prod.tfvars   ...
```

## Удаленное состояние (S3-backend)

```mermaid
flowchart LR
    subgraph CI["GitHub Actions"]
        P["plan job<br/>env: dev-plan / stage-plan / prod-plan"]
        A["apply job<br/>env: dev / stage / prod<br/>(approval)"]
    end
    subgraph S3["S3: MinIO / Yandex Object Storage"]
        B1["future20-tfstate-dev-sprint11<br/>infra/vm/terraform.tfstate<br/>+ .tflock"]
        B2["future20-tfstate-stage-..."]
        B3["future20-tfstate-prod-..."]
    end
    YC["Yandex Cloud<br/>folder dev / stage / prod"]
    P -- "ключ tf-dev / tf-stage / tf-prod" --> S3
    A -- "ключ tf-dev / tf-stage / tf-prod" --> S3
    P -- "SA viewer" --> YC
    A -- "SA editor" --> YC
```

`envs/<env>/backend.tf` содержит пустой блок `backend "s3" {}` (partial configuration).
Параметры подставляются при `terraform init -backend-config=<env>.s3.tfbackend`:

| Параметр | Значение | Зачем |
| --- | --- | --- |
| `bucket` | `future20-tfstate-<env>-<suffix>` (dev: `future20-tfstate-dev-sprint11`) | Отдельный бакет на каждую среду. Имена бакетов Object Storage уникальны во всем Yandex Cloud, поэтому нужен суффикс. Для локального MinIO имя переопределяется через `TF_BACKEND_BUCKET` |
| `key` | `infra/vm/terraform.tfstate` | Путь к state внутри бакета |
| `region` | `ru-central1` | Регион (для MinIO формальный) |
| `use_lockfile` | `true` | Блокировка state lock-файлом в бакете (Terraform >= 1.10, без DynamoDB) |
| `use_path_style` | `true` | Адресация `endpoint/bucket` (MinIO, Yandex Object Storage) |
| `skip_*` | `true` | Отключение AWS-специфичных проверок для не-AWS S3 |

Секретов в коде нет. Endpoint и ключи передаются только переменными окружения:

| Переменная | Пример | Где задается в CI |
| --- | --- | --- |
| `AWS_ENDPOINT_URL_S3` | `http://localhost:9100` / `https://storage.yandexcloud.net` | Environment variable `S3_ENDPOINT` |
| `AWS_ACCESS_KEY_ID` | `tf-dev` | Environment secret `S3_ACCESS_KEY` |
| `AWS_SECRET_ACCESS_KEY` | - | Environment secret `S3_SECRET_KEY` |

Почему состояние не может оказаться локальным:

1. В каждом окружении объявлен `backend "s3"`; без `-backend-config` `init` не выполнится.
2. `scripts/tf.sh` перед `plan` / `apply` проверяет, что в каталоге среды нет `*.tfstate`
   и что `.terraform/terraform.tfstate` указывает на backend `s3`.
3. В pipeline шаг `State must not be committed` падает, если в git попал `*.tfstate`.
4. `*.tfstate`, `*.tfplan` в `.gitignore`.

Хранилище:

- **Изоляция**: на каждую среду свой бакет и свой ключ доступа с политикой только на этот бакет.
  Ключ dev не может прочитать state prod (проверено, см. ниже).
- **Версионирование** бакетов включено: испорченный state можно откатить на прошлую версию.
- **Блокировка**: `use_lockfile` создает `<key>.tflock` на время операции, параллельный запуск
  ждет до `-lock-timeout=5m`. Дополнительно в pipeline стоит `concurrency: terraform-<env>`.
- Для Yandex Object Storage дополнительно включается шифрование бакета ключом KMS
  (на стороне бакета, в коде backend ничего менять не нужно).

## Скрипт `scripts/tf.sh`

Одна точка входа и для CI, и для локальной работы, поэтому pipeline и ручной запуск
выполняют одинаковые команды.

```
scripts/tf.sh <dev|stage|prod> <init|validate|plan|apply|show>
```

| Действие | Что делает | Обязательные переменные |
| --- | --- | --- |
| `init` | `terraform init -reconfigure -backend-config=<env>.s3.tfbackend` (плюс `-backend-config=bucket=$TF_BACKEND_BUCKET`, если переменная задана), затем проверка, что backend = s3 | `AWS_ENDPOINT_URL_S3`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` |
| `validate` | `terraform fmt -check -recursive -diff` и `terraform validate` | - |
| `plan` | проверка отсутствия локального state; `terraform plan -lock-timeout=5m -var-file=<env>.tfvars -out=<env>.tfplan -detailed-exitcode`; текстовая версия в `<env>.tfplan.txt`; выход `has_changes=true/false` (в CI пишется в `GITHUB_OUTPUT`) | S3-ключи, `TF_VAR_cloud_id`, `TF_VAR_folder_id`, `TF_VAR_ssh_public_key_path` |
| `show` | `terraform show <env>.tfplan` | - |
| `apply` | `terraform apply <env>.tfplan` - **только сохраненный план**; без файла плана завершается с ошибкой | S3-ключи, `TF_VAR_cloud_id`, `TF_VAR_folder_id` |

Общие правила скрипта: `set -eu`, `TF_IN_AUTOMATION=1`, `TF_INPUT=0` (никаких интерактивных
вопросов), окружение проверяется по белому списку `dev|stage|prod`, POSIX sh (работает на runner
и в alpine-образе `hashicorp/terraform`).

Доступ к Yandex Cloud для `plan` / `apply`: `TF_VAR_sa_key_file` (путь к JSON-ключу сервисного
аккаунта) или `YC_TOKEN`. SSH-ключ ВМ: `TF_VAR_ssh_public_key_path`.

`ssh_public_key_path` намеренно не задан в `<env>.tfvars`: значение из `-var-file` имеет приоритет
над `TF_VAR_*`, и путь из tfvars перекрыл бы ключ, который pipeline пишет в `$RUNNER_TEMP/ssh.pub`
(на runner `plan` упал бы с ошибкой `no file exists`). Ошибка найдена при запуске на Yandex Cloud.

## Pipeline `.github/workflows/terraform.yml`

GitHub запускает workflow только из `.github/workflows` в **корне** репозитория.
Файл лежит в `Task2Advanced/.github/workflows/` по структуре сдачи. Для включения его нужно
скопировать в `<repo>/.github/workflows/terraform.yml`: все пути уже рассчитаны на запуск из корня
(`working-directory: Task2Advanced`).

```mermaid
flowchart LR
    T["trigger:<br/>pull_request / push main /<br/>workflow_dispatch"] --> L["lint<br/>fmt, validate,<br/>no tfstate in git,<br/>trivy config"]
    T --> E["targets<br/>список сред"]
    L --> P["plan (matrix env)<br/>tf.sh init<br/>tf.sh plan<br/>plan -> Summary<br/>plan -> artifact"]
    E --> P
    P --> G{"main и (push<br/>или apply=true)?"}
    G -- нет --> X["конец<br/>(PR: только план)"]
    G -- да --> W["approval<br/>GitHub Environment<br/>Required reviewers"]
    W --> A["apply (matrix, max-parallel 1)<br/>download artifact<br/>tf.sh init<br/>tf.sh apply plan"]
```

### Триггеры

| Событие | Что происходит |
| --- | --- |
| `pull_request` в `main` (изменены `terraform/`, `scripts/`, workflow) | `lint` + `plan` для всех сред, план в Summary. `apply` не запускается |
| `push` в `main` (после merge) | `lint` + `plan` + `apply` для dev -> stage -> prod, stage и prod ждут approval |
| `workflow_dispatch` (кнопка Run workflow) | Выбор среды и флаг `apply`. `plan` всегда, `apply` только при `apply = true`, из ветки `main` и после approval |

### Jobs

1. **lint** - без секретов и без backend:
   `terraform fmt -check`, `init -backend=false` + `validate` для каждой среды,
   проверка, что в git нет `*.tfstate`, сканер безопасности IaC `trivy config`
   (HIGH/CRITICAL валят сборку).
2. **targets** - формирует список сред: все три или одна выбранная в `workflow_dispatch`.
3. **plan** (matrix по средам, GitHub Environment `<env>-plan`):
   - креды пишутся в `$RUNNER_TEMP` с `umask 077`, а не в рабочий каталог, и удаляются в `always()`;
   - `scripts/tf.sh <env> init` - подключение к S3-backend;
   - `scripts/tf.sh <env> plan` - план в файл;
   - текст плана в Job Summary для ревью;
   - бинарный план - artifact с `retention-days: 1` (на PR не сохраняется).
4. **apply** (matrix, `max-parallel: 1`, GitHub Environment `<env>`):
   - выполняется только для `main` и только при `push` или `workflow_dispatch` с `apply = true`;
   - job стартует только после нажатия **Approve and deploy** ревьюером (правило Environment);
   - скачивает **тот же** план из artifact и применяет его через `tf.sh apply` - повторного
     планирования нет, применяется ровно то, что было согласовано.

### Approval (apply "по кнопке")

Settings -> Environments:

| Environment | Защита | Секреты / переменные |
| --- | --- | --- |
| `dev-plan`, `stage-plan`, `prod-plan` | без ревьюеров | SA с ролью `viewer` на каталог среды, S3-ключ среды |
| `dev` | без ревьюеров (автоприменение после merge) | SA с ролью `editor` на каталог dev, S3-ключ dev |
| `stage` | Required reviewers: 1 | SA `editor` на каталог stage, S3-ключ stage |
| `prod` | Required reviewers: 2, Deployment branches: только `main`, Wait timer: 5 мин, запрет self-review | SA `editor` на каталог prod, S3-ключ prod |

Секреты и переменные каждого Environment:

| Имя | Тип | Описание |
| --- | --- | --- |
| `YC_SA_KEY_JSON` | secret | JSON-ключ сервисного аккаунта Yandex Cloud |
| `S3_ACCESS_KEY` | secret | Ключ доступа к бакету state этой среды |
| `S3_SECRET_KEY` | secret | Секрет ключа |
| `S3_ENDPOINT` | variable | Endpoint S3 |
| `YC_CLOUD_ID` | variable | ID облака |
| `YC_FOLDER_ID` | variable | ID каталога среды |
| `SSH_PUBLIC_KEY` | variable | Публичный SSH-ключ для ВМ среды |

### Безопасность и изоляция

- `permissions: contents: read` - минимальные права `GITHUB_TOKEN`.
- Разделение прав: plan работает с read-only SA (`viewer`), apply - с SA `editor`,
  секреты apply доступны только после approval.
- Каждая среда: свой каталог Yandex Cloud, свой SA, свой бакет state и свой S3-ключ.
  Компрометация dev не дает доступа к prod.
- Секреты GitHub маскируются в логах; файлы ключей создаются в `$RUNNER_TEMP` с правами 600 и удаляются.
- Pull request из форков не получают секретов (поведение GitHub по умолчанию), для них
  выполняется только `lint`.
- `concurrency: terraform-<env>` + `use_lockfile`: одна операция над state среды одновременно.
- Бинарный план живет 1 день, так как может содержать чувствительные значения.
- Сторонние actions фиксируются по версии (в production - по commit SHA).
- Дальнейшее улучшение: вместо статического `YC_SA_KEY_JSON` использовать Workload Identity
  Federation Yandex Cloud с OIDC-токеном GitHub (`permissions: id-token: write`), без долгоживущих ключей.

### Альтернатива для GitLab CI

Логика переносится один к одному: stages `lint`, `plan`, `apply`; `apply` с `when: manual`
и `environment: name: <env>` + Protected environments для approval;
секреты - masked/protected CI/CD variables с `environment_scope`; план передается через `artifacts`
с `expire_in: 1 day`. Скрипт `scripts/tf.sh` не меняется.

## Подготовка Yandex Cloud

Выполняется один раз на облако и на каждую среду.

### 1. Сервисный аккаунт `sa-terraform` (вручную в консоли)

Cloud Console -> каталог -> Identity and Access Management -> Сервисные аккаунты:

| Что | Значение |
| --- | --- |
| Имя | `sa-terraform` |
| Роли на каталог | `editor` (ВМ, диски, сеть, сервисные аккаунты) и `storage.admin` |
| Ключ | Авторизованный ключ (JSON) -> `.secrets/yc-sa-key.json`, в CI - секрет `YC_SA_KEY_JSON` |

`storage.admin` нужна только для подготовки бакета: с одной ролью `editor` бакет создается,
но включение версионирования и изменение ACL завершаются `PermissionDenied`.
Для работы yc выбран ключ сервисного аккаунта, а не `yc init`: для аккаунтов организации
`yc init` открывает браузер, что не работает в контейнере и в CI.

### 2. Бакет, SA и ключ среды (`scripts/yc-bootstrap.sh`)

```bash
# yc и jq в контейнере, каталог .secrets смонтирован в /secrets
yc config set service-account-key /secrets/yc-sa-key.json
SECRETS_DIR=/secrets ./scripts/yc-bootstrap.sh dev sprint11
```

Скрипт создает (повторный запуск безопасен, секреты в вывод не попадают):

| Ресурс | Права | Куда пишется секрет |
| --- | --- | --- |
| Бакет `future20-tfstate-<env>-<suffix>`, версионирование включено | - | - |
| SA `sa-tfstate-<env>` | `FULL_CONTROL` в ACL **только своего** бакета, ролей на каталог нет | - |
| Статический ключ `sa-tfstate-<env>` | - | `.secrets/s3-<env>.env` (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_ENDPOINT_URL_S3`) |
| ID облака, каталога и подсети | - | `.secrets/yc.env` (`YC_CLOUD_ID`, `YC_FOLDER_ID`, `YC_SUBNET_ID`) |

Если в каталоге нет подсети в `ru-central1-a`, скрипт создает сеть `default` и подсеть.
После запуска имя бакета прописывается в `terraform/envs/<env>/<env>.s3.tfbackend`,
ID подсети - в `<env>.tfvars`.

### 3. Квоты нового облака

У нового облака квота `compute.hddDisks.size` - **20 ГБ на зону**. Поэтому в dev диски уменьшены
до 8 ГБ (загрузочный, минимум образа `ubuntu-2204-lts`) + 8 ГБ (данные).
Для stage и prod квоты нужно заранее повысить: Cloud Console -> облако -> Квоты -> Compute Cloud.

## Локальный запуск

### 1. Поднять MinIO

```bash
cd minio
cp .env.example .env        # задать свои пароли
docker compose up -d        # minio + minio-init (бакеты, версионирование, пользователи tf-<env>)
```

S3 API: `http://localhost:9100`, консоль: `http://localhost:9101`.
Порты 9100/9101 выбраны, чтобы не конфликтовать с другим MinIO на 9000/9001.

Что делают файлы каталога `minio/`:

| Файл | Что делает |
| --- | --- |
| `docker-compose.yml` | Сервис `minio` (`bitnamilegacy/minio:2025.4.22`, порты только на `127.0.0.1`, том `minio-data`, healthcheck) и разовый сервис `minio-init` (`bitnamilegacy/minio-client`), который стартует после того, как `minio` стал healthy, и запускает `init.sh` |
| `init.sh` | Для каждой среды: бакет `future20-tfstate-<env>`, включение версионирования, запрет анонимного доступа, политика `tf-<env>-policy` (List/Get/Put/Delete только на свой бакет), пользователь `tf-<env>` с этой политикой. Повторный запуск безопасен (`--ignore-existing`) |
| `.env.example` | Шаблон `.env`: `MINIO_ROOT_USER`, `MINIO_ROOT_PASSWORD`, `TF_DEV_SECRET`, `TF_STAGE_SECRET`, `TF_PROD_SECRET`. Сам `.env` исключен из git |

`ci/terraformrc` - CLI-конфиг Terraform: провайдеры `registry.terraform.io/*/*` берутся
из зеркала `https://terraform-mirror.yandexcloud.net/`, прямое обращение к реестру отключено.

### 2. Переменные

```bash
export TF_CLI_CONFIG_FILE=$PWD/ci/terraformrc      # зеркало провайдеров Yandex Cloud
export AWS_ENDPOINT_URL_S3=http://localhost:9100
export AWS_ACCESS_KEY_ID=tf-dev
export AWS_SECRET_ACCESS_KEY=<TF_DEV_SECRET из minio/.env>
export TF_BACKEND_BUCKET=future20-tfstate-dev       # в MinIO бакеты без суффикса

export TF_VAR_cloud_id=<cloud_id>
export TF_VAR_folder_id=<folder_id dev>
export YC_TOKEN=$(yc iam create-token)
export TF_VAR_ssh_public_key_path=~/.ssh/future20_dev.pub
```

### 3. init / plan / apply

```bash
./scripts/tf.sh dev init
./scripts/tf.sh dev validate
./scripts/tf.sh dev plan
./scripts/tf.sh dev apply
```

Без локальной установки Terraform - то же самое в контейнере:

```bash
docker run --rm -it --network future20-tfstate_default \
  -v "$PWD":/work -w /work --entrypoint /bin/sh \
  -e TF_CLI_CONFIG_FILE=/work/ci/terraformrc \
  -e AWS_ENDPOINT_URL_S3=http://minio:9000 \
  -e AWS_ACCESS_KEY_ID=tf-dev -e AWS_SECRET_ACCESS_KEY=... \
  -e TF_BACKEND_BUCKET=future20-tfstate-dev \
  hashicorp/terraform:1.17.2 -c "./scripts/tf.sh dev init"
```

### Запуск на Yandex Cloud (Docker, из каталога `repo-result`)

Секреты берутся из `.secrets` (каталог исключен из git) и монтируются только на чтение:

```bash
docker run --rm -v "$PWD/Task2Advanced:/work" -v "$PWD/.secrets:/secrets:ro" -w /work \
  --entrypoint /bin/sh \
  --env-file .secrets/s3-dev.env --env-file .secrets/yc.env \
  -e TF_CLI_CONFIG_FILE=/work/ci/terraformrc \
  -e TF_VAR_sa_key_file=/secrets/yc-sa-key.json \
  -e TF_VAR_ssh_public_key_path=/secrets/future20_test_ed25519.pub \
  hashicorp/terraform:1.17.2 -c '
    export TF_VAR_cloud_id=$YC_CLOUD_ID TF_VAR_folder_id=$YC_FOLDER_ID
    ./scripts/tf.sh dev init && ./scripts/tf.sh dev plan && ./scripts/tf.sh dev apply'
```

Удаление тестовой среды (в `tf.sh` нет `destroy`, чтобы его нельзя было вызвать из pipeline):

```bash
terraform -chdir=terraform/envs/dev destroy -var-file=dev.tfvars
```

## Что проверено

### Локально (MinIO)

Terraform 1.17.2 (Docker-образ `hashicorp/terraform`), провайдер `yandex-cloud/yandex` 0.255.0
из зеркала Yandex, MinIO `bitnamilegacy/minio:2025.4.22`.

| N | Проверка | Результат |
| --- | --- | --- |
| 1 | `tf.sh dev init` без переменных S3 | Ошибка `required environment variables are not set` |
| 2 | `tf.sh <env> init` + `validate` для dev / stage / prod с ключом своей среды | `Successfully configured the backend "s3"`, `The configuration is valid`, backend type = s3 |
| 3 | Запись state в бакет (`terraform workspace new ci-check`) | В `future20-tfstate-dev` появился `env:/ci-check/infra/vm/terraform.tfstate`; после `workspace delete` бакет пуст |
| 4 | Ключ `tf-dev` к бакету prod (`mc ls`, `tf.sh prod init`) | `Access Denied` / `403 Forbidden` - изоляция сред работает |
| 5 | `tf.sh stage plan` при наличии локального `terraform.tfstate` | Ошибка `local *.tfstate found ... state must be stored only in S3` |
| 6 | `tf.sh dev plan` с фиктивным токеном Yandex Cloud | `Acquiring state lock` / `Releasing state lock` в S3 отработали; план остановился на запросе образа (`OAuth token is invalid`) - для реального `plan` нужны креды облака |
| 7 | `terraform fmt -check -recursive` | OK |

### На Yandex Cloud (среда dev)

Облако `cloud-typhoon-175`, каталог `default`, бакет `future20-tfstate-dev-sprint11`.

| N | Проверка | Результат |
| --- | --- | --- |
| 1 | `yc-bootstrap.sh dev sprint11` | Бакет с `VERSIONING_ENABLED`, в ACL `PERMISSION_FULL_CONTROL` только для `sa-tfstate-dev`, ключ в `.secrets/s3-dev.env` |
| 2 | То же, у `sa-terraform` только роль `editor` | Бакет создан, изменение версионирования и ACL - `PermissionDenied`; после добавления `storage.admin` - OK |
| 3 | `tf.sh dev init` | Backend `s3` на `storage.yandexcloud.net`, провайдер 0.255.0 из зеркала |
| 4 | `tf.sh dev plan` | `Acquiring state lock` / `Releasing state lock` - `use_lockfile` работает в Object Storage; `Plan: 2 to add` (ВМ + диск данных); `has_changes=true` |
| 5 | Первый `tf.sh dev apply` (диски 15 + 20 ГБ HDD) | Диск данных создан, ВМ - `ResourceExhausted: The limit on total size of network-hdd disks has exceeded for zone ru-central1-a`; выполнен `destroy` |
| 6 | `tf.sh dev plan` + `apply` (диски 10 + 10 ГБ) | `Apply complete! Resources: 2 added`; ВМ `future20-dev-vm-01`: прерываемая, 2 vCPU / 20% / 2 ГБ, публичный IP |
| 7 | SSH `devops@<external_ip>` тестовым ключом | `cloud-init status: done`; `vdb` 10 ГБ, ext4, смонтирован в `/data`, запись в `/etc/fstab` |
| 8 | `terraform destroy` | `Resources: 2 destroyed`; в каталоге нет ВМ и дисков, `state list` пуст |
| 9 | `tf.sh dev plan`, путь к SSH-ключу задан и в `dev.tfvars`, и в `TF_VAR_ssh_public_key_path` | `no file exists at /root/.ssh/future20_dev.pub`: tfvars перекрывает `TF_VAR_*`. Путь убран из tfvars всех сред |

Проверки 6-8 выполнялись с дисками 10 + 10 ГБ. Затем dev переведен на 8 + 8 ГБ: для этой
конфигурации выполнен только `plan`.

Stage и prod на Yandex Cloud не разворачивались (нужно повышение квот).

Pipeline GitHub Actions не запускался (по условиям работы ничего не публикуется);
все его шаги вызывают `scripts/tf.sh`, проверенный выше.
