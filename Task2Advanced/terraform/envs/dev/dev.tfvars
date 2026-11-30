# dev: минимальные ресурсы, прерываемая ВМ, публичный IP для удобства разработки.
project     = "future20"
environment = "dev"
zone        = "ru-central1-a"
labels      = { owner = "platform-team", cost_center = "dev" }

vm_count      = 1
cores         = 2
memory        = 2
core_fraction = 20
preemptible   = true

image_family   = "ubuntu-2204-lts"
boot_disk_size = 8 # минимум образа ubuntu-2204-lts; квота HDD нового облака: 20 ГБ на зону
boot_disk_type = "network-hdd"

data_disk_size = 8
data_disk_type = "network-hdd"

subnet_id          = "e9bcaukpgm2mergmvvou" # подсеть default-ru-central1-a
nat                = true
security_group_ids = []

ssh_user = "devops"
# ssh_public_key_path не задается здесь: значение из -var-file перекрыло бы
# TF_VAR_ssh_public_key_path, через которую ключ передают CI и tf.sh.
