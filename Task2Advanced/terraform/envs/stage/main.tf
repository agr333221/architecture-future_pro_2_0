# Окружение: значения задаются в <env>.tfvars, логика одна и та же для всех сред.

locals {
  name_prefix = "${var.project}-${var.environment}"

  labels = merge(var.labels, {
    project     = var.project
    environment = var.environment
  })
}

module "vm" {
  source = "../../modules/vm"
  count  = var.vm_count

  name   = format("%s-vm-%02d", local.name_prefix, count.index + 1)
  zone   = var.zone
  labels = local.labels

  cores         = var.cores
  memory        = var.memory
  core_fraction = var.core_fraction
  preemptible   = var.preemptible

  image_family   = var.image_family
  boot_disk_size = var.boot_disk_size
  boot_disk_type = var.boot_disk_type

  data_disk_size = var.data_disk_size
  data_disk_type = var.data_disk_type

  subnet_id          = var.subnet_id
  nat                = var.nat
  security_group_ids = var.security_group_ids

  ssh_user       = var.ssh_user
  ssh_public_key = file(pathexpand(var.ssh_public_key_path))
}
