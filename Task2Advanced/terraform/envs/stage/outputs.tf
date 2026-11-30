output "vms" {
  description = "Сводка по ВМ окружения."
  value = {
    for vm in module.vm : vm.name => {
      id           = vm.instance_id
      fqdn         = vm.fqdn
      zone         = vm.zone
      internal_ip  = vm.internal_ip
      external_ip  = vm.external_ip
      boot_disk_id = vm.boot_disk_id
      data_disk_id = vm.data_disk_id
      ssh          = vm.ssh_command
    }
  }
}

output "instance_ids" {
  description = "Список ID ВМ."
  value       = module.vm[*].instance_id
}

output "internal_ips" {
  description = "Список внутренних IP."
  value       = module.vm[*].internal_ip
}
