#!/usr/bin/env bash
set -euo pipefail

REGION="${AWS_REGION:-us-east-1}"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
BUCKET="athena-duckdb-demo-${ACCOUNT_ID}"
WORKGROUP="duckdb-demo-wg"
DB_NAME="demo_db"

echo "Cleaning up demo resources in Account ${ACCOUNT_ID} (${REGION})..."

aws glue delete-table --region "${REGION}" --database-name "${DB_NAME}" --name orders_parquet || true
aws glue delete-database --region "${REGION}" --name "${DB_NAME}" || true
aws s3 rb "s3://${BUCKET}" --force --region "${REGION}" || true
aws athena delete-work-group --region "${REGION}" --work-group "${WORKGROUP}" --recursive-delete-option || true

echo "All demo AWS resources deleted."
