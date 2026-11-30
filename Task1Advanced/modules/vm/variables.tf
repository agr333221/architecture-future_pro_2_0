# -----------------------------------------------------------------------------
# Входные параметры модуля vm.
# В модуле нет значений, привязанных к окружению: имена, размеры, подсети,
# ключи и метки приходят снаружи (из envs/<env>/<env>.tfvars).
# Значения по умолчанию заданы только для технических параметров,
# одинаковых для любого окружения.
# -----------------------------------------------------------------------------

# --- Идентификация -----------------------------------------------------------

variable "name" {
  description = "Имя ВМ (используется также как hostname и префикс имени диска)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][-a-z0-9]{1,61}[a-z0-9]$", var.name))
    error_message = "name: 3-63 символа, строчные латинские буквы, цифры и '-', начинается с буквы."
  }
}

variable "zone" {
  description = "Зона доступности, в которой создаются ВМ и диск (например, ru-central1-a)."
  type        = string
}

variable "labels" {
  description = "Метки (labels), навешиваемые на ВМ и диски."
  type        = map(string)
  default     = {}
}

# --- Вычислительные ресурсы --------------------------------------------------

variable "platform_id" {
  description = "Платформа (тип процессора) Yandex Compute."
  type        = string
  default     = "standard-v3"
}

variable "cores" {
  description = "Количество vCPU."
  type        = number

  validation {
    condition     = var.cores >= 2 && var.cores <= 96 && var.cores % 2 == 0
    error_message = "cores: четное число от 2 до 96."
  }
}

variable "memory" {
  description = "Объем RAM, ГБ."
  type        = number

  validation {
    condition     = var.memory >= 1 && var.memory <= 640
    error_message = "memory: от 1 до 640 ГБ."
  }
}

variable "core_fraction" {
  description = "Гарантированная доля vCPU, % (20, 50 или 100)."
  type        = number
  default     = 100

  validation {
    condition     = contains([20, 50, 100], var.core_fraction)
    error_message = "core_fraction: допустимы 20, 50 или 100."
  }
}

variable "preemptible" {
  description = "Прерываемая ВМ (дешевле, может быть остановлена облаком). Подходит для dev."
  type        = bool
  default     = false
}

# --- Загрузочный диск --------------------------------------------------------

variable "image_id" {
  description = "ID образа загрузочного диска. Если null - используется последний образ из image_family."
  type        = string
  default     = null
}

variable "image_family" {
  description = "Семейство образов, из которого берется последний образ (если image_id не задан)."
  type        = string
  default     = "ubuntu-2204-lts"
}

variable "boot_disk_size" {
  description = "Размер загрузочного диска, ГБ."
  type        = number
  default     = 20
}

variable "boot_disk_type" {
  description = "Тип загрузочного диска: network-hdd, network-ssd, network-ssd-nonreplicated."
  type        = string
  default     = "network-ssd"
}

# --- Подключаемый (дополнительный) диск --------------------------------------

variable "data_disk_size" {
  description = "Размер подключаемого диска, ГБ. 0 - диск не создается."
  type        = number

  validation {
    condition     = var.data_disk_size >= 0
    error_message = "data_disk_size: число >= 0."
  }
}

variable "data_disk_type" {
  description = "Тип подключаемого диска."
  type        = string
  default     = "network-hdd"

  validation {
    condition     = contains(["network-hdd", "network-ssd", "network-ssd-nonreplicated", "network-ssd-io-m3"], var.data_disk_type)
    error_message = "data_disk_type: network-hdd, network-ssd, network-ssd-nonreplicated или network-ssd-io-m3."
  }
}

variable "data_disk_mount_point" {
  description = "Точка монтирования подключаемого диска внутри ВМ (форматирование и монтирование делает cloud-init)."
  type        = string
  default     = "/data"
}

# --- Сеть ---------------------------------------------------------------------

variable "subnet_id" {
  description = "ID подсети VPC, к которой подключается ВМ."
  type        = string
}

variable "nat" {
  description = "Выдать ВМ публичный IP (one-to-one NAT)."
  type        = bool
  default     = false
}

variable "private_ip" {
  description = "Фиксированный внутренний IP. null - адрес выдается из подсети автоматически."
  type        = string
  default     = null
}

variable "security_group_ids" {
  description = "Список ID групп безопасности для сетевого интерфейса."
  type        = list(string)
  default     = []
}

# --- Доступ -------------------------------------------------------------------

variable "ssh_user" {
  description = "Имя пользователя, создаваемого cloud-init."
  type        = string
  default     = "ubuntu"
}

variable "ssh_public_key" {
  description = "Публичный SSH-ключ (содержимое .pub файла), который добавляется пользователю ssh_user."
  type        = string

  validation {
    condition     = can(regex("^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp[0-9]+) ", var.ssh_public_key))
    error_message = "ssh_public_key: ожидается публичный ключ OpenSSH (ssh-ed25519 / ssh-rsa / ecdsa-...)."
  }
}

variable "service_account_id" {
  description = "ID сервисного аккаунта, привязываемого к ВМ (для доступа к API облака без ключей). null - без SA."
  type        = string
  default     = null
}
