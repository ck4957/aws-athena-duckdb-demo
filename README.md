# AWS Athena + DuckDB: Local-to-Cloud SQL in 5 Minutes

Companion repository for the hands-on engineering demo showing how to attach an **Amazon Athena (DuckDB Preview)** workgroup directly inside a local **DuckDB v2.0.1** session and run hybrid SQL joins combining S3 Parquet data with a local CSV file.

## Prerequisites

- **DuckDB `v2.0.1` or newer** (`brew install duckdb`)
- **AWS CLI v2** (latest, released Dec 2026+ for DuckDB engine & Arrow streaming support: `brew install awscli`)
- Valid AWS credentials (`aws sts get-caller-identity`) with permissions in [`iam-policy.json`](./iam-policy.json)

## Quickstart

### 1. Provision the Demo Workgroup & Sample S3/Glue Dataset

```bash
chmod +x setup_aws.sh cleanup_aws.sh
./setup_aws.sh
```

This creates:
- Athena workgroup `duckdb-demo-wg` using **Engine: `DuckDB`** and **Managed query results: Enabled**
- A 250,000-row Parquet dataset (`orders.parquet`) uploaded to S3
- Glue Data Catalog database `demo_db` and table `orders_parquet`

### 2. Run Local-to-Cloud SQL in DuckDB

Launch `duckdb` from the repo root and run the statements in [`queries.sql`](./queries.sql):

```sql
-- 1. Register AWS extension repo, install & load Athena extension
CREATE EXTENSION REPOSITORY IF NOT EXISTS aws.amazon.com;
INSTALL athena FROM aws.amazon.com;
LOAD athena FROM aws.amazon.com;

-- 2. Authenticate using your local AWS CLI / SSO credential chain
CREATE SECRET athena_creds (
    TYPE aws,
    PROVIDER credential_chain,
    REGION 'us-east-1',
    REFRESH 'auto'
);

-- 3. Attach your DuckDB-enabled Athena workgroup
ATTACH 'arn:aws:athena' AS my_athena (
    TYPE athena,
    Region 'us-east-1',
    WorkGroup 'duckdb-demo-wg',
    Secret 'athena_creds'
);

-- 4. Inspect Glue Data Catalog tables
SHOW ALL TABLES;

-- 5. Hybrid Query: S3 Parquet table (via Athena) + Local CSV
SELECT
    r.region_name,
    COUNT(*) AS total_orders,
    ROUND(SUM(c.amount), 2) AS total_revenue
FROM my_athena.demo_db.orders_parquet c
JOIN read_csv('data/store_regions.csv') r
    ON c.store_id = r.store_id
WHERE c.order_date >= '2026-01-01'
GROUP BY r.region_name
ORDER BY total_revenue DESC;
```

## Two Gotchas to Watch Out For

1. **Workgroup Engine Version:** Pointing `ATTACH` at a standard Athena Engine v3 (Trino) workgroup will fail. Create a dedicated workgroup with `SelectedEngineVersion: DuckDB` and enable **Managed query results** for Apache Arrow streaming.
2. **Filter Pushdown:** Verify with `EXPLAIN` that your `WHERE` filters and heavy aggregations push down into `ATHENA_ARROW_SCAN` in the cloud so DuckDB doesn't pull entire S3 tables over the network to your laptop.

## Clean Up AWS Resources

Remove all AWS resources created by `setup_aws.sh` so you incur zero ongoing charges:

```bash
./cleanup_aws.sh
```
