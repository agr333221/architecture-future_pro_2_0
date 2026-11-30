#!/bin/sh
# Инициализация MinIO для Terraform state:
#   - бакет future20-tfstate-<env> на каждое окружение;
#   - версионирование (можно откатить испорченный state);
#   - пользователь tf-<env> с политикой доступа только к своему бакету.
set -eu

mc alias set local http://minio:9000 "$MINIO_ROOT_USER" "$MINIO_ROOT_PASSWORD"

for env in dev stage prod; do
  bucket="future20-tfstate-$env"
  user="tf-$env"
  case "$env" in
    dev)   secret="$TF_DEV_SECRET" ;;
    stage) secret="$TF_STAGE_SECRET" ;;
    prod)  secret="$TF_PROD_SECRET" ;;
  esac

  mc mb --ignore-existing "local/$bucket"
  mc version enable "local/$bucket"
  mc anonymous set none "local/$bucket"

  cat > "/tmp/$user.json" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["s3:ListBucket", "s3:GetBucketLocation", "s3:GetBucketVersioning"],
      "Resource": ["arn:aws:s3:::$bucket"]
    },
    {
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
      "Resource": ["arn:aws:s3:::$bucket/*"]
    }
  ]
}
EOF

  mc admin policy create local "$user-policy" "/tmp/$user.json"
  mc admin user add local "$user" "$secret"
  mc admin policy attach local "$user-policy" --user "$user" || true
  echo "bucket $bucket and user $user are ready"
done
