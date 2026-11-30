# Удаленное состояние в S3-совместимом хранилище (MinIO / Yandex Object Storage / AWS S3).
# Блок намеренно пустой (partial configuration): параметры бакета лежат в <env>.s3.tfbackend,
# endpoint и ключи доступа приходят только из переменных окружения:
#   AWS_ENDPOINT_URL_S3, AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY.
# Инициализация: terraform init -backend-config=<env>.s3.tfbackend
terraform {
  backend "s3" {}
}
