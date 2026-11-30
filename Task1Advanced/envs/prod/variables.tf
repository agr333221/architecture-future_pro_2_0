# Переменные окружения. Файл одинаковый для dev/stage/prod,
# различаются только значения в <env>.tfvars.

# --- Доступ к облаку (передаются через TF_VAR_*, не через tfvars) -----------

variable "cloud_id" {
  description = "ID облака Yandex Cloud."
  type        = string
}

variable "folder_id" {
  description = "ID каталога Yandex Cloud, отдельного для каждого окружения."
  type        = string
}

variable "sa_key_file" {
  description = "Путь к JSON-ключу сервисного аккаунта. null - используется YC_TOKEN."
  type        = string
  default     = null
}

# --- Общие параметры окружения -----------------------------------------------

variable "project" {
  description = "Короткое имя проекта, префикс имен ресурсов."
  type        = string
}

variable "environment" {
  description = "Имя окружения."
  type        = string

  validation {
    condition     = contains(["dev", "stage", "prod"], var.environment)
    error_message = "environment: dev, stage или prod."
  }
}

variable "zone" {
  description = "Зона доступности."
  type        = string
}

variable "labels" {
  description = "Дополнительные метки ресурсов."
  type        = map(string)
  default     = {}
}

# --- Параметры ВМ (передаются в модуль) -------------------------------------

variable "vm_count" {
  description = "Количество одинаковых ВМ в окружении."
  type        = number
}

variable "cores" {
  description = "vCPU на ВМ."
  type        = number
}

variable "memory" {
  description = "RAM на ВМ, ГБ."
  type        = number
}

variable "core_fraction" {
  description = "Гарантированная доля vCPU, %."
  type        = number
}

variable "preemptible" {
  description = "Прерываемые ВМ."
  type        = bool
}

variable "image_family" {
  description = "Семейство образов загрузочного диска."
  type        = string
}

variable "boot_disk_size" {
  description = "Размер загрузочного диска, ГБ."
  type        = number
}

variable "boot_disk_type" {
  description = "Тип загрузочного диска."
  type        = string
}

variable "data_disk_size" {
  description = "Размер подключаемого диска, ГБ (0 - без диска)."
  type        = number
}

variable "data_disk_type" {
  description = "Тип подключаемого диска."
  type        = string
}

variable "subnet_id" {
  description = "ID подсети окружения."
  type        = string
}

variable "nat" {
  description = "Выдавать публичный IP."
  type        = bool
}

variable "security_group_ids" {
  description = "Группы безопасности."
  type        = list(string)
  default     = []
}

variable "ssh_user" {
  description = "Пользователь для входа по SSH."
  type        = string
}

variable "ssh_public_key_path" {
  description = "Путь к публичному SSH-ключу (.pub)."
  type        = string
}
