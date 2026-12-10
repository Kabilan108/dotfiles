# shellcheck shell=bash

endpoint=""
access_key=""
secret_key=""
while IFS='=' read -r key value || [ -n "$key" ]; do
  case "$key" in
    R2_ENDPOINT) endpoint="$value" ;;
    R2_ACCESS_KEY_ID) access_key="$value" ;;
    R2_SECRET_ACCESS_KEY) secret_key="$value" ;;
  esac
done < "$PAGEBIN_R2_CREDENTIALS"

case "$endpoint $access_key $secret_key" in
  *REPLACE_ME*)
    echo "pagebin-r2-sync: $PAGEBIN_R2_CREDENTIALS is still the placeholder" >&2
    exit 1
    ;;
esac
if [ -z "$endpoint" ] || [ -z "$access_key" ] || [ -z "$secret_key" ]; then
  echo "pagebin-r2-sync: $PAGEBIN_R2_CREDENTIALS needs R2_ENDPOINT, R2_ACCESS_KEY_ID and R2_SECRET_ACCESS_KEY" >&2
  exit 1
fi

export RCLONE_CONFIG=/dev/null
export RCLONE_S3_PROVIDER=Cloudflare
export RCLONE_S3_ENDPOINT="$endpoint"
export RCLONE_S3_ACCESS_KEY_ID="$access_key"
export RCLONE_S3_SECRET_ACCESS_KEY="$secret_key"

rclone sync ":s3:$PAGEBIN_R2_BUCKET" "$PAGEBIN_R2_MIRROR" \
  --metadata \
  --fast-list \
  --use-server-modtime \
  --stats-one-line \
  --stats-log-level NOTICE \
  --stats 1m
