# Задание 1. Модульная инфраструктура для нескольких сред

Переиспользуемый Terraform-модуль `vm` для Yandex Cloud и три окружения (`dev`, `stage`, `prod`),
которые вызывают один и тот же модуль с разными параметрами из своих `.tfvars`.

## Структура

```
Task1Advanced/
  modules/
    vm/
      main.tf                       ресурсы: ВМ + подключаемый диск + сетевой интерфейс
      variables.tf                  входные параметры модуля (с валидацией)
      outputs.tf                    выходы: id, имя, IP, id дисков, ssh-команда
      versions.tf                   требования к Terraform и провайдеру
      templates/cloud-init.yaml.tftpl  cloud-init: пользователь, SSH-ключ, монтирование диска
  envs/
    dev/    main.tf variables.tf outputs.tf versions.tf dev.tfvars
    stage/  main.tf variables.tf outputs.tf versions.tf stage.tfvars
    prod/   main.tf variables.tf outputs.tf versions.tf prod.tfvars
```

`*.tf` во всех окружениях одинаковые - различаются только `.tfvars`.
Это и есть проверка переиспользуемости: новое окружение = копия каталога + новый `.tfvars`.

## Что делает модуль `modules/vm`

1. Находит образ загрузочного диска: явный `image_id` или последний образ из `image_family`.
2. Создает **подключаемый диск** `yandex_compute_disk` (если `data_disk_size > 0`).
   Диск - отдельный ресурс с `auto_delete = false`, поэтому данные переживают пересоздание ВМ.
3. Создает **ВМ** `yandex_compute_instance`:
   - vCPU, RAM, гарантированная доля vCPU, прерываемость;
   - загрузочный диск заданного размера и типа;
   - подключаемый диск как `secondary_disk` с `device_name = "data"`;
   - **сеть**: интерфейс в подсети `subnet_id`, опционально публичный IP (`nat`),
     фиксированный внутренний IP и группы безопасности;
   - через cloud-init создает пользователя `ssh_user` с ключом `ssh_public_key`,
     форматирует подключаемый диск в ext4 и монтирует его в `data_disk_mount_point`.
4. Навешивает метки `managed_by = terraform`, `module = vm` плюс переданные `labels`.

Внутри модуля нет значений конкретного окружения: имя, зона, размеры, подсеть, ключ и метки приходят
только через переменные. Значения по умолчанию есть лишь у технических параметров,
одинаковых для всех сред (платформа, семейство образа, точка монтирования и т.п.).

## Входные параметры модуля

Обязательные параметры из задания выделены.

| Параметр | Тип | По умолчанию | Описание |
| --- | --- | --- | --- |
| `name` | string | - | Имя ВМ (и hostname), 3-63 символа `[a-z0-9-]` |
| `zone` | string | - | Зона доступности |
| `labels` | map(string) | `{}` | Метки ресурсов |
| `platform_id` | string | `standard-v3` | Платформа Compute |
| **`cores`** | number | - | **Количество ядер (vCPU)**, четное 2..96 |
| **`memory`** | number | - | **Объем RAM, ГБ**, 1..640 |
| `core_fraction` | number | `100` | Гарантированная доля vCPU: 20 / 50 / 100 |
| `preemptible` | bool | `false` | Прерываемая ВМ |
| `image_id` | string | `null` | ID образа (приоритетнее `image_family`) |
| `image_family` | string | `ubuntu-2204-lts` | Семейство образа |
| `boot_disk_size` | number | `20` | Размер загрузочного диска, ГБ |
| `boot_disk_type` | string | `network-ssd` | Тип загрузочного диска |
| **`data_disk_size`** | number | - | **Подключаемый диск**, ГБ (0 - не создавать) |
| `data_disk_type` | string | `network-hdd` | Тип подключаемого диска |
| `data_disk_mount_point` | string | `/data` | Точка монтирования подключаемого диска |
| **`subnet_id`** | string | - | **ID подсети** |
| `nat` | bool | `false` | Публичный IP |
| `private_ip` | string | `null` | Фиксированный внутренний IP |
| `security_group_ids` | list(string) | `[]` | Группы безопасности |
| `ssh_user` | string | `ubuntu` | Пользователь ВМ |
| **`ssh_public_key`** | string | - | **SSH-ключ** (содержимое `.pub`) |
| `service_account_id` | string | `null` | Сервисный аккаунт ВМ |

Для `name`, `cores`, `memory`, `core_fraction`, `data_disk_size`, `data_disk_type`, `ssh_public_key`
заданы блоки `validation`: ошибка ввода видна на этапе `plan`, а не при обращении к API.

## Выходы модуля

| Выход | Описание |
| --- | --- |
| `instance_id` | ID ВМ |
| `name` | Имя ВМ |
| `fqdn` | Внутреннее FQDN |
| `zone` | Зона |
| `internal_ip` | Внутренний IP |
| `external_ip` | Публичный IP или `null` |
| `subnet_id` | ID подсети |
| `boot_disk_id` | ID загрузочного диска |
| `data_disk_id` | ID подключаемого диска или `null` |
| `ssh_command` | Готовая команда `ssh user@ip` |

Выходы окружения (`envs/<env>/outputs.tf`): `vms` (сводная карта по всем ВМ), `instance_ids`, `internal_ips`.

## Различия окружений

| Параметр | dev | stage | prod |
| --- | --- | --- | --- |
| Зона | ru-central1-a | ru-central1-b | ru-central1-a |
| Количество ВМ | 1 | 1 | 2 |
| vCPU / RAM | 2 / 2 ГБ | 2 / 4 ГБ | 4 / 8 ГБ |
| Доля vCPU | 20% | 50% | 100% |
| Прерываемая | да | нет | нет |
| Загрузочный диск | 8 ГБ HDD | 20 ГБ SSD | 30 ГБ SSD |
| Подключаемый диск | 8 ГБ HDD | 50 ГБ SSD | 100 ГБ SSD |
| Публичный IP | да | нет | нет |
| Группы безопасности | нет | да | да |

В dev указана реальная подсеть тестового облака (на ней модуль проверен `apply`, см. ниже).
Значения `subnet_id` и `security_group_ids` в stage и prod - заглушки, их нужно заменить
на ID реальных ресурсов каталога окружения.

Сеть (VPC и подсеть) модулем не создается намеренно: по условию модуль принимает `subnet_id`,
а сети и группы безопасности - общие ресурсы каталога среды с другим жизненным циклом.
Модуль создает сетевой интерфейс ВМ в этой подсети, публичный IP и привязку групп безопасности.

## Как запустить

### Подготовка

1. Terraform >= 1.6 (или Docker-образ `hashicorp/terraform`).
2. Доступ к Yandex Cloud - секреты не хранятся в коде:

```bash
# вариант 1: токен
export YC_TOKEN=$(yc iam create-token)
# вариант 2: ключ сервисного аккаунта
export TF_VAR_sa_key_file=/path/to/key.json

export TF_VAR_cloud_id=<cloud_id>
export TF_VAR_folder_id=<folder_id окружения>
```

3. SSH-ключ для окружения (путь указан в `ssh_public_key_path` в `.tfvars`):

```bash
ssh-keygen -t ed25519 -N "" -f ~/.ssh/future20_dev
```

4. Если `registry.terraform.io` недоступен - зеркало Yandex в `~/.terraformrc`:

```hcl
provider_installation {
  network_mirror {
    url     = "https://terraform-mirror.yandexcloud.net/"
    include = ["registry.terraform.io/*/*"]
  }
  direct {
    exclude = ["registry.terraform.io/*/*"]
  }
}
```

### dev

```bash
cd envs/dev
terraform init
terraform plan  -var-file=dev.tfvars -out=dev.tfplan
terraform apply dev.tfplan
# или одной командой:
terraform apply -var-file=dev.tfvars
```

### stage

```bash
cd envs/stage
terraform init
terraform plan  -var-file=stage.tfvars -out=stage.tfplan
terraform apply stage.tfplan
```

### prod

```bash
cd envs/prod
terraform init
terraform plan  -var-file=prod.tfvars -out=prod.tfplan
terraform apply prod.tfplan
```

### Удаление

```bash
terraform destroy -var-file=<env>.tfvars
```

В этом задании состояние хранится локально в каталоге окружения (у каждого окружения свой state).
Удаленное хранение состояния в S3 и CI/CD реализованы в `Task2Advanced`.

## Использование модуля в другом проекте

```hcl
module "app_vm" {
  source = "../../modules/vm"   # или git::https://.../Task1Advanced.git//modules/vm?ref=v1.0.0

  name           = "billing-prod-vm-01"
  zone           = "ru-central1-a"
  cores          = 4
  memory         = 8
  data_disk_size = 100
  subnet_id      = "e9b..."
  ssh_public_key = file("~/.ssh/id_ed25519.pub")
}
```

## Что проверено

Проверки выполнены локально в контейнере `hashicorp/terraform` (v1.17.2), провайдер
`yandex-cloud/yandex` v0.255.0 из зеркала `terraform-mirror.yandexcloud.net`:

| Проверка | Результат |
| --- | --- |
| `terraform fmt -check -recursive` | OK |
| `terraform init -backend=false` в dev / stage / prod | OK |
| `terraform validate` в dev / stage / prod | `Success! The configuration is valid.` |
| `terraform console -var-file=<env>.tfvars` (загрузка tfvars, вычисление `count`) | dev = 1 ВМ, stage = 1 ВМ, prod = 2 ВМ |

Тот же модуль (копия в `Task2Advanced/terraform/modules/vm`) проверен в Yandex Cloud на среде dev:
`plan` и `apply` создали ВМ и подключаемый диск, по SSH подтверждено, что cloud-init отработал
и диск смонтирован в `/data`, затем `destroy` удалил ресурсы. Подробности - в
[README задания 2](../Task2Advanced/README.md#на-yandex-cloud-среда-dev). Stage и prod
в облаке не разворачивались.
