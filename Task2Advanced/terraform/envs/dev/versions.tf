terraform {
  required_version = ">= 1.10.0" # use_lockfile для S3-backend

  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = ">= 0.120.0"
    }
  }
}

# Аутентификация не хранится в коде:
#   - либо файл ключа сервисного аккаунта (var.sa_key_file),
#   - либо переменная окружения YC_TOKEN (IAM/OAuth-токен).
# cloud_id и folder_id передаются через TF_VAR_cloud_id / TF_VAR_folder_id.
provider "yandex" {
  cloud_id                 = var.cloud_id
  folder_id                = var.folder_id
  zone                     = var.zone
  service_account_key_file = var.sa_key_file
}
