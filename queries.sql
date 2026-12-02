-- AWS Athena + DuckDB (v2.0.1+) Local-to-Cloud SQL Demo
-- Run interactively inside `duckdb` from the repository root.

-- 1. Register the official AWS DuckDB extension repository & install Athena
CREATE EXTENSION REPOSITORY IF NOT EXISTS aws.amazon.com;
INSTALL athena FROM aws.amazon.com;
LOAD athena FROM aws.amazon.com;

-- 2. Authenticate via local AWS CLI / SSO credential chain (no hardcoded keys)
CREATE SECRET athena_creds (
    TYPE aws,
    PROVIDER credential_chain,
    REGION 'us-east-1',
    REFRESH 'auto'
);

-- 3. Attach your DuckDB-enabled Athena workgroup as a catalog
ATTACH 'arn:aws:athena' AS my_athena (
    TYPE athena,
    Region 'us-east-1',
    WorkGroup 'duckdb-demo-wg',
    Secret 'athena_creds'
);

-- 4. Verify Glue Data Catalog tables are visible
SHOW ALL TABLES;

-- 5. Enable timer & run the hybrid Cloud + Local CSV join
.timer on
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

-- 6. Verify Filter & Aggregation Pushdown (look for ATHENA_ARROW_SCAN)
EXPLAIN
SELECT
    store_id,
    COUNT(*) AS orders,
    ROUND(SUM(amount), 2) AS revenue
FROM my_athena.demo_db.orders_parquet
WHERE order_date >= '2026-01-01'
GROUP BY store_id;
