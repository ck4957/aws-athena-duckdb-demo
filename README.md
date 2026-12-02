# AWS Athena + DuckDB: Local-to-Cloud SQL in 5 Minutes

> **Watch the 5-minute hands-on walkthrough on YouTube:** https://www.youtube.com/watch?v=typEbA2Zb5k

Companion repository for the hands-on engineering demo showing how to attach an **Amazon Athena (DuckDB Preview)** workgroup directly inside a local **DuckDB v2.0.1** session and run hybrid SQL joins combining S3 Parquet data with a local CSV file.

All AWS infrastructure is defined with **AWS CDK (TypeScript)** under [`cdk/`](./cdk/). Only local Parquet generation and upload live in [`scripts/seed_data.sh`](./scripts/seed_data.sh).

## Prerequisites

- **Node.js 20+** and **AWS CDK v2** (`npx cdk`)
- **DuckDB `v2.0.1` or newer** (`brew install duckdb`)
- **AWS CLI v2** (Dec 2026+ build for Athena DuckDB engine & Arrow streaming support: `brew install awscli`)
- Valid AWS credentials (`aws sts get-caller-identity`)

## Quickstart

### 1. Provision AWS Infrastructure with CDK

```bash
cd cdk
npm install
npx cdk bootstrap   # only needed once per AWS account/region
npx cdk deploy
```

This provisions:
- **Amazon S3 bucket** (`athena-duckdb-demo-<account>-<region>`, encrypted, auto-deleted on `cdk destroy`)
- **AWS Glue Data Catalog** database `demo_db` and external Parquet table `orders_parquet`
- **Amazon Athena Workgroup** `duckdb-demo-wg` configured with **Engine: `DuckDB`** and **Managed query results: Enabled**
- **Least-privilege IAM Managed Policy** (`AthenaDuckDbDemoAccess-<region>`)

> **Tip:** Want to create `duckdb-demo-wg` manually in the AWS Console first? Pass `-c createWorkgroup=false` to `npx cdk deploy`.

### 2. Generate & Upload the Sample Parquet Dataset (Local DuckDB)

```bash
cd ..
chmod +x scripts/seed_data.sh
./scripts/seed_data.sh
```

This generates a 250,000-row synthetic `orders.parquet` file locally with DuckDB and uploads it to the CDK-provisioned S3 bucket.

### 3. Run Local-to-Cloud SQL in DuckDB

Launch `duckdb` from the repo root and run [`queries.sql`](./queries.sql):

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

1. **Workgroup Engine Version:** Pointing `ATTACH` at a classic Athena Engine v3 (Trino) workgroup (`primary`) fails immediately. Use a dedicated workgroup with `SelectedEngineVersion: DuckDB` and **Managed query results** enabled for Apache Arrow streaming.
2. **Filter Pushdown:** Verify with `EXPLAIN` that your `WHERE` filters and heavy aggregations push down into `ATHENA_ARROW_SCAN` in the cloud so DuckDB doesn't pull entire S3 tables over the network to your laptop.

## Clean Up AWS Resources

Tear down everything provisioned by CDK (including the S3 bucket and its objects) so you incur zero ongoing charges:

```bash
cd cdk
npx cdk destroy
```
