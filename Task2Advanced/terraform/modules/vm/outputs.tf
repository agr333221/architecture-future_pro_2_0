output "instance_id" {
  description = "ID созданной ВМ."
  value       = yandex_compute_instance.this.id
}

output "name" {
  description = "Имя ВМ."
  value       = yandex_compute_instance.this.name
}

output "fqdn" {
  description = "Внутреннее FQDN ВМ."
  value       = yandex_compute_instance.this.fqdn
}

output "zone" {
  description = "Зона доступности ВМ."
  value       = yandex_compute_instance.this.zone
}

output "internal_ip" {
  description = "Внутренний IP-адрес ВМ."
  value       = yandex_compute_instance.this.network_interface[0].ip_address
}

output "external_ip" {
  description = "Публичный IP-адрес (null, если nat = false)."
  value       = var.nat ? yandex_compute_instance.this.network_interface[0].nat_ip_address : null
}

output "subnet_id" {
  description = "ID подсети, к которой подключена ВМ."
  value       = yandex_compute_instance.this.network_interface[0].subnet_id
}

output "boot_disk_id" {
  description = "ID загрузочного диска."
  value       = yandex_compute_instance.this.boot_disk[0].disk_id
}

output "data_disk_id" {
  description = "ID подключаемого диска (null, если диск не создавался)."
  value       = try(yandex_compute_disk.data[0].id, null)
}

output "ssh_command" {
  description = "Команда для подключения по SSH (через публичный IP, если он есть, иначе через внутренний)."
  value = format(
    "ssh %s@%s",
    var.ssh_user,
    var.nat ? yandex_compute_instance.this.network_interface[0].nat_ip_address : yandex_compute_instance.this.network_interface[0].ip_address
  )
}
