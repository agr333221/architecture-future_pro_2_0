# prod: 2 ВМ, 100% vCPU, SSD-диски, без публичного IP (доступ через bastion/VPN).
project     = "future20"
environment = "prod"
zone        = "ru-central1-a"
labels      = { owner = "platform-team", cost_center = "prod", criticality = "high" }

vm_count      = 2
cores         = 4
memory        = 8
core_fraction = 100
preemptible   = false

image_family   = "ubuntu-2204-lts"
boot_disk_size = 30
boot_disk_type = "network-ssd"

data_disk_size = 100
data_disk_type = "network-ssd"

subnet_id          = "e9bprodsubnet0000000" # заменить на ID подсети prod
nat                = false
security_group_ids = ["enpprodsg00000000000"] # заменить на ID группы безопасности prod

ssh_user = "devops"
# ssh_public_key_path не задается здесь: значение из -var-file перекрыло бы
# TF_VAR_ssh_public_key_path, через которую ключ передают CI и tf.sh.
