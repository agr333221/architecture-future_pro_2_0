# -----------------------------------------------------------------------------
# Модуль vm: ВМ Yandex Compute + подключаемый диск + сетевой интерфейс.
# -----------------------------------------------------------------------------

# Образ загрузочного диска: либо явный image_id, либо последний образ семейства.
data "yandex_compute_image" "this" {
  count  = var.image_id == null ? 1 : 0
  family = var.image_family
}

locals {
  image_id          = var.image_id != null ? var.image_id : data.yandex_compute_image.this[0].id
  data_disk_enabled = var.data_disk_size > 0
  data_device_name  = "data"

  labels = merge(var.labels, {
    managed_by = "terraform"
    module     = "vm"
  })

  # cloud-init: пользователь + SSH-ключ, форматирование и монтирование data-диска.
  user_data = templatefile("${path.module}/templates/cloud-init.yaml.tftpl", {
    ssh_user          = var.ssh_user
    ssh_public_key    = trimspace(var.ssh_public_key)
    data_disk_enabled = local.data_disk_enabled
    data_device       = "/dev/disk/by-id/virtio-${local.data_device_name}"
    mount_point       = var.data_disk_mount_point
  })
}

# --- Подключаемый диск ---------------------------------------------------------
# Отдельный ресурс, чтобы данные переживали пересоздание ВМ (auto_delete = false).
resource "yandex_compute_disk" "data" {
  count = local.data_disk_enabled ? 1 : 0

  name   = "${var.name}-data"
  zone   = var.zone
  type   = var.data_disk_type
  size   = var.data_disk_size
  labels = local.labels
}

# --- Виртуальная машина --------------------------------------------------------
resource "yandex_compute_instance" "this" {
  name        = var.name
  hostname    = var.name
  zone        = var.zone
  platform_id = var.platform_id
  labels      = local.labels

  service_account_id        = var.service_account_id
  allow_stopping_for_update = true

  resources {
    cores         = var.cores
    memory        = var.memory
    core_fraction = var.core_fraction
  }

  scheduling_policy {
    preemptible = var.preemptible
  }

  boot_disk {
    auto_delete = true

    initialize_params {
      image_id = local.image_id
      size     = var.boot_disk_size
      type     = var.boot_disk_type
    }
  }

  dynamic "secondary_disk" {
    for_each = local.data_disk_enabled ? [1] : []

    content {
      disk_id     = yandex_compute_disk.data[0].id
      device_name = local.data_device_name
      auto_delete = false
    }
  }

  # Сеть: интерфейс в переданной подсети, опционально публичный IP и группы безопасности.
  network_interface {
    subnet_id          = var.subnet_id
    nat                = var.nat
    ip_address         = var.private_ip
    security_group_ids = var.security_group_ids
  }

  metadata = {
    user-data          = local.user_data
    serial-port-enable = "0"
  }

  lifecycle {
    # Новый образ в семействе не должен приводить к пересозданию ВМ.
    ignore_changes = [boot_disk[0].initialize_params[0].image_id]
  }
}
