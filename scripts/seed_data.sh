#!/usr/bin/env bash
set -euo pipefail

# Generate a 250,000-row sample Parquet dataset locally with DuckDB
# and upload it to the S3 bucket provisioned by the CDK stack.

REGION="${AWS_REGION:-us-east-1}"
STACK_NAME="${CDK_STACK_NAME:-AthenaDuckDbDemoStack}"
BUCKET="${1:-}"

if [[ -z "${BUCKET}" ]]; then
  BUCKET="$(aws cloudformation describe-stacks \
    --region "${REGION}" \
    --stack-name "${STACK_NAME}" \
    --query "Stacks[0].Outputs[?OutputKey=='DemoBucketName'].OutputValue" \
    --output text)"
fi

if [[ -z "${BUCKET}" || "${BUCKET}" == "None" ]]; then
  echo "ERROR: Could not resolve DemoBucketName from stack '${STACK_NAME}'. Pass bucket name as \$1." >&2
  exit 1
fi

TMP_PARQUET="$(mktemp -t orders_XXXXXX.parquet)"
trap 'rm -f "${TMP_PARQUET}"' EXIT

echo "Generating 250,000 synthetic order rows with DuckDB..."
duckdb -c "
COPY (
  SELECT
    i AS order_id,
    101 + (i % 8) AS store_id,
    DATE '2025-01-01' + CAST((i % 700) AS INTEGER) AS order_date,
    ROUND(15.0 + ((i * 37) % 485) + ((i % 99) / 100.0), 2) AS amount,
    CASE (i % 4)
      WHEN 0 THEN 'completed'
      WHEN 1 THEN 'completed'
      WHEN 2 THEN 'shipped'
      ELSE 'refunded'
    END AS status
  FROM range(1, 250001) t(i)
) TO '${TMP_PARQUET}' (FORMAT PARQUET);
"

echo "Uploading orders.parquet to s3://${BUCKET}/orders_parquet/orders.parquet ..."
aws s3 cp "${TMP_PARQUET}" "s3://${BUCKET}/orders_parquet/orders.parquet" --region "${REGION}"
echo "Done! Dataset is ready for Athena DuckDB queries."
