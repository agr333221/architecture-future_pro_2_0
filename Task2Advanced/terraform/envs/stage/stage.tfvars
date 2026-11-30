# stage: близко к prod по типам дисков, но меньше по объему, без публичного IP.
project     = "future20"
environment = "stage"
zone        = "ru-central1-b"
labels      = { owner = "platform-team", cost_center = "stage" }

vm_count      = 1
cores         = 2
memory        = 4
core_fraction = 50
preemptible   = false

image_family   = "ubuntu-2204-lts"
boot_disk_size = 20
boot_disk_type = "network-ssd"

data_disk_size = 50
data_disk_type = "network-ssd"

subnet_id          = "e2lstagesubnet000000" # заменить на ID подсети stage
nat                = false
security_group_ids = ["enpstagesg0000000000"] # заменить на ID группы безопасности stage

ssh_user = "devops"
# ssh_public_key_path не задается здесь: значение из -var-file перекрыло бы
# TF_VAR_ssh_public_key_path, через которую ключ передают CI и tf.sh.
