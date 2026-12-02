#!/usr/bin/env bash
set -euo pipefail

REGION="${AWS_REGION:-us-east-1}"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
BUCKET="athena-duckdb-demo-${ACCOUNT_ID}"
WORKGROUP="duckdb-demo-wg"
DB_NAME="demo_db"

echo "Using AWS Account: ${ACCOUNT_ID} | Region: ${REGION}"

# 1. Create Athena DuckDB workgroup with Managed Query Results (Arrow streaming)
aws athena create-work-group \
  --region "${REGION}" \
  --name "${WORKGROUP}" \
  --description "DuckDB engine preview workgroup for local-to-cloud SQL demo" \
  --configuration '{"EngineVersion":{"SelectedEngineVersion":"DuckDB"},"ManagedQueryResultsConfiguration":{"Enabled":true},"EnforceWorkGroupConfiguration":true}'

# 2. Generate a 250,000-row sample Parquet dataset locally with DuckDB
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
) TO 'orders.parquet' (FORMAT PARQUET);
"

# 3. Create S3 bucket and upload Parquet dataset
aws s3 mb "s3://${BUCKET}" --region "${REGION}"
aws s3 cp orders.parquet "s3://${BUCKET}/orders_parquet/orders.parquet" --region "${REGION}"
rm -f orders.parquet

# 4. Register Glue database and Parquet table
aws glue create-database \
  --region "${REGION}" \
  --database-input "{\"Name\":\"${DB_NAME}\",\"Description\":\"Demo database for Athena DuckDB local-to-cloud SQL\"}"

aws glue create-table \
  --region "${REGION}" \
  --database-name "${DB_NAME}" \
  --table-input "{
    \"Name\": \"orders_parquet\",
    \"TableType\": \"EXTERNAL_TABLE\",
    \"Parameters\": {\"classification\": \"parquet\"},
    \"StorageDescriptor\": {
      \"Columns\": [
        {\"Name\": \"order_id\", \"Type\": \"bigint\"},
        {\"Name\": \"store_id\", \"Type\": \"bigint\"},
        {\"Name\": \"order_date\", \"Type\": \"date\"},
        {\"Name\": \"amount\", \"Type\": \"double\"},
        {\"Name\": \"status\", \"Type\": \"string\"}
      ],
      \"Location\": \"s3://${BUCKET}/orders_parquet/\",
      \"InputFormat\": \"org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat\",
      \"OutputFormat\": \"org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat\",
      \"SerdeInfo\": {\"SerializationLibrary\": \"org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe\"}
    }
  }"

echo "Setup complete! Launch DuckDB and run queries.sql."
