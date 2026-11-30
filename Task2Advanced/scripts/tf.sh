#!/bin/sh
# -----------------------------------------------------------------------------
# Единая точка запуска Terraform для CI и для локальной работы.
#
#   scripts/tf.sh <env> <action>
#     env:    dev | stage | prod
#     action: init | validate | plan | apply | show
#
# Переменные окружения:
#   AWS_ENDPOINT_URL_S3     endpoint S3 (MinIO / https://storage.yandexcloud.net)  [init]
#   AWS_ACCESS_KEY_ID       ключ доступа к бакету state окружения                 [init/plan/apply]
#   AWS_SECRET_ACCESS_KEY   секрет ключа                                          [init/plan/apply]
#   YC_SERVICE_ACCOUNT_KEY_FILE или YC_TOKEN   доступ к Yandex Cloud             [plan/apply]
#   TF_VAR_cloud_id, TF_VAR_folder_id                                             [plan/apply]
#   TF_VAR_ssh_public_key_path   путь к публичному SSH-ключу                     [plan/apply]
#   TF_BACKEND_BUCKET       (необязательно) другое имя бакета state, например
#                           future20-tfstate-dev для локального MinIO           [init]
#
# Скрипт POSIX sh: работает и на runner GitHub Actions, и в образе hashicorp/terraform (alpine).
# -----------------------------------------------------------------------------
set -eu

usage() {
  echo "usage: $0 <dev|stage|prod> <init|validate|plan|apply|show>" >&2
  exit 2
}

[ $# -eq 2 ] || usage
ENV="$1"
ACTION="$2"

case "$ENV" in
  dev|stage|prod) ;;
  *) echo "ERROR: unknown environment '$ENV'" >&2; usage ;;
esac

ROOT_DIR=$(cd "$(dirname "$0")/.." && pwd)
ENV_DIR="$ROOT_DIR/terraform/envs/$ENV"
PLAN_FILE="$ENV.tfplan"

export TF_IN_AUTOMATION=1
export TF_INPUT=0

require_vars() {
  missing=""
  for v in "$@"; do
    eval "val=\${$v:-}"
    [ -n "$val" ] || missing="$missing $v"
  done
  if [ -n "$missing" ]; then
    echo "ERROR: required environment variables are not set:$missing" >&2
    exit 1
  fi
}

# Защита от локального state: в каталоге окружения не должно быть *.tfstate,
# а после init backend обязан быть s3.
assert_remote_state() {
  if ls "$ENV_DIR"/*.tfstate >/dev/null 2>&1; then
    echo "ERROR: local *.tfstate found in $ENV_DIR - state must be stored only in S3" >&2
    exit 1
  fi
  if [ -f "$ENV_DIR/.terraform/terraform.tfstate" ] && \
     ! grep -q '"type": "s3"' "$ENV_DIR/.terraform/terraform.tfstate"; then
    echo "ERROR: backend is not s3 - run '$0 $ENV init'" >&2
    exit 1
  fi
}

tf() {
  terraform -chdir="$ENV_DIR" "$@"
}

case "$ACTION" in
  init)
    require_vars AWS_ENDPOINT_URL_S3 AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY
    if [ -n "${TF_BACKEND_BUCKET:-}" ]; then
      tf init -reconfigure -backend-config="$ENV.s3.tfbackend" -backend-config="bucket=$TF_BACKEND_BUCKET"
    else
      tf init -reconfigure -backend-config="$ENV.s3.tfbackend"
    fi
    assert_remote_state
    ;;

  validate)
    tf fmt -check -recursive -diff
    tf validate
    ;;

  plan)
    require_vars AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY TF_VAR_cloud_id TF_VAR_folder_id TF_VAR_ssh_public_key_path
    assert_remote_state
    # -detailed-exitcode: 0 - изменений нет, 2 - есть изменения, 1 - ошибка.
    set +e
    tf plan -lock-timeout=5m -var-file="$ENV.tfvars" -out="$PLAN_FILE" -detailed-exitcode
    rc=$?
    set -e
    case $rc in
      0) has_changes=false ;;
      2) has_changes=true ;;
      *) exit $rc ;;
    esac
    echo "has_changes=$has_changes"
    # В GitHub Actions значение доступно следующим шагам как steps.<id>.outputs.has_changes.
    if [ -n "${GITHUB_OUTPUT:-}" ]; then
      echo "has_changes=$has_changes" >> "$GITHUB_OUTPUT"
    fi
    tf show -no-color "$PLAN_FILE" > "$ENV_DIR/$ENV.tfplan.txt"
    ;;

  show)
    tf show -no-color "$PLAN_FILE"
    ;;

  apply)
    require_vars AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY TF_VAR_cloud_id TF_VAR_folder_id
    assert_remote_state
    # Применяется только заранее сохраненный и согласованный план, без повторного планирования.
    if [ ! -f "$ENV_DIR/$PLAN_FILE" ]; then
      echo "ERROR: plan file $PLAN_FILE not found - apply runs only from a reviewed plan" >&2
      exit 1
    fi
    tf apply -lock-timeout=5m "$PLAN_FILE"
    ;;

  *)
    echo "ERROR: unknown action '$ACTION'" >&2
    usage
    ;;
esac
