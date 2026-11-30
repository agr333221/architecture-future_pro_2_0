#!/bin/sh
# -----------------------------------------------------------------------------
# Подготовка Yandex Cloud для remote state одной среды (выполняется один раз).
#
#   scripts/yc-bootstrap.sh <dev|stage|prod> <suffix>
#
# Создает (если еще нет):
#   - бакет future20-tfstate-<env>-<suffix> с версионированием;
#   - сервисный аккаунт sa-tfstate-<env> с FULL_CONTROL только на этот бакет (ACL);
#   - статический ключ этого аккаунта -> $SECRETS_DIR/s3-<env>.env;
#   - файл $SECRETS_DIR/yc.env с ID облака, каталога и подсети в ru-central1-a.
#
# Требования:
#   - yc CLI, jq;
#   - yc авторизован ключом сервисного аккаунта sa-terraform
#     (yc config set service-account-key <key.json>) с ролями editor и storage.admin
#     на каталог: editor не позволяет включать версионирование и менять ACL бакета;
#   - SA_KEY_FILE - путь к JSON-ключу sa-terraform (по нему определяется каталог).
#
# Секреты в stdout не выводятся. Повторный запуск безопасен.
# -----------------------------------------------------------------------------
set -eu

[ $# -eq 2 ] || { echo "usage: $0 <dev|stage|prod> <suffix>" >&2; exit 2; }
ENV="$1"
SUFFIX="$2"
case "$ENV" in dev|stage|prod) ;; *) echo "ERROR: unknown environment '$ENV'" >&2; exit 2 ;; esac

SECRETS_DIR=${SECRETS_DIR:-/secrets}
SA_KEY_FILE=${SA_KEY_FILE:-$SECRETS_DIR/yc-sa-key.json}
ZONE=${ZONE:-ru-central1-a}
BUCKET="future20-tfstate-$ENV-$SUFFIX"
SA_NAME="sa-tfstate-$ENV"

need() { [ -n "$2" ] && [ "$2" != null ] || { echo "ERROR: empty $1" >&2; exit 1; }; }

SA_TF=$(jq -r .service_account_id "$SA_KEY_FILE")
FOLDER_ID=$(yc iam service-account get --id "$SA_TF" --format json | jq -r .folder_id)
need folder_id "$FOLDER_ID"
yc config set folder-id "$FOLDER_ID"
CLOUD_ID=$(yc resource-manager folder get "$FOLDER_ID" --format json | jq -r .cloud_id)
need cloud_id "$CLOUD_ID"
yc config set cloud-id "$CLOUD_ID"
echo "cloud=$CLOUD_ID folder=$FOLDER_ID"

SUBNET_ID=$(yc vpc subnet list --format json | jq -r --arg z "$ZONE" '[.[] | select(.zone_id==$z)][0].id // empty')
if [ -z "$SUBNET_ID" ]; then
  echo "subnet in $ZONE not found, creating network default"
  yc vpc network get --name default >/dev/null 2>&1 || yc vpc network create --name default >/dev/null
  yc vpc subnet create --name "default-$ZONE" --network-name default \
    --zone "$ZONE" --range 10.128.0.0/24 >/dev/null
  SUBNET_ID=$(yc vpc subnet get --name "default-$ZONE" --format json | jq -r .id)
fi
need subnet_id "$SUBNET_ID"
echo "subnet=$SUBNET_ID"
printf 'YC_CLOUD_ID=%s\nYC_FOLDER_ID=%s\nYC_SUBNET_ID=%s\n' "$CLOUD_ID" "$FOLDER_ID" "$SUBNET_ID" > "$SECRETS_DIR/yc.env"

yc iam service-account get --name "$SA_NAME" >/dev/null 2>&1 || yc iam service-account create --name "$SA_NAME" >/dev/null
SA_ID=$(yc iam service-account get --name "$SA_NAME" --format json | jq -r .id)
need sa_id "$SA_ID"
echo "sa $SA_NAME=$SA_ID"

yc storage bucket get --name "$BUCKET" >/dev/null 2>&1 || yc storage bucket create --name "$BUCKET" >/dev/null
yc storage bucket update --name "$BUCKET" --versioning versioning-enabled \
  --grants "grant-type=grant-type-account,grantee-id=$SA_ID,permission=permission-full-control" >/dev/null
yc storage bucket get --name "$BUCKET" --full --format json | jq '{name, versioning, acl}'

if [ ! -s "$SECRETS_DIR/s3-$ENV.env" ]; then
  tmp=$(mktemp)
  yc iam access-key create --service-account-id "$SA_ID" --format json > "$tmp"
  umask 077
  printf 'AWS_ACCESS_KEY_ID=%s\nAWS_SECRET_ACCESS_KEY=%s\nAWS_ENDPOINT_URL_S3=https://storage.yandexcloud.net\n' \
    "$(jq -r .access_key.key_id "$tmp")" "$(jq -r .secret "$tmp")" > "$SECRETS_DIR/s3-$ENV.env"
  rm -f "$tmp"
  echo "static key written to $SECRETS_DIR/s3-$ENV.env"
else
  echo "$SECRETS_DIR/s3-$ENV.env already exists, key not recreated"
fi
echo "bucket=$BUCKET - set it in terraform/envs/$ENV/$ENV.s3.tfbackend"
