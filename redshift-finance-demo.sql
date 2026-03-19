/* ============================================================
   1) Database layout: Bronze/Silver/Gold/Audit
   ============================================================ */
CREATE SCHEMA IF NOT EXISTS finance_demo_bronze;
CREATE SCHEMA IF NOT EXISTS finance_demo_silver;
CREATE SCHEMA IF NOT EXISTS finance_demo_gold;
CREATE SCHEMA IF NOT EXISTS finance_demo_audit;
CREATE SCHEMA IF NOT EXISTS tickit;

CREATE TABLE dev.tickit.sales AS
SELECT * FROM sample_data_dev.tickit.sales;

CREATE TABLE dev.tickit.users AS
SELECT * FROM sample_data_dev.tickit.users;

CREATE TABLE dev.tickit.date AS
SELECT * FROM sample_data_dev.tickit.date;

/* ============================================================
   2) RBAC roles (RUN ONCE)
   ============================================================ */
-- NOTE: If these roles already exist, Redshift will error. Run once or drop first.
CREATE ROLE finance_analyst;
CREATE ROLE finance_ops;
CREATE ROLE finance_auditor;

-- Grant schema usage (tighten further if desired)
GRANT USAGE ON SCHEMA finance_demo_bronze TO ROLE finance_ops, ROLE finance_auditor;
GRANT USAGE ON SCHEMA finance_demo_silver TO ROLE finance_analyst, ROLE finance_ops, ROLE finance_auditor;
GRANT USAGE ON SCHEMA finance_demo_gold   TO ROLE finance_analyst, ROLE finance_ops,  ROLE finance_auditor;
GRANT USAGE ON SCHEMA finance_demo_audit  TO ROLE finance_auditor;

-- Grant tables select (tighten further if desired)
GRANT SELECT ON ALL TABLES IN SCHEMA finance_demo_bronze TO ROLE finance_ops, ROLE finance_auditor;
GRANT SELECT ON ALL TABLES IN SCHEMA finance_demo_silver TO ROLE finance_analyst, ROLE finance_ops, ROLE finance_auditor;
GRANT SELECT ON ALL TABLES IN SCHEMA finance_demo_gold   TO ROLE finance_analyst, ROLE finance_ops,  ROLE finance_auditor;
GRANT SELECT ON ALL TABLES IN SCHEMA finance_demo_audit  TO ROLE finance_auditor;

--- Alter default privileges to allow select if new tables are added
ALTER DEFAULT PRIVILEGES IN SCHEMA finance_demo_bronze
GRANT SELECT ON TABLES TO ROLE finance_ops, ROLE finance_auditor;
ALTER DEFAULT PRIVILEGES IN SCHEMA finance_demo_silver
GRANT SELECT ON TABLES TO ROLE finance_analyst, ROLE finance_ops, ROLE finance_auditor;
ALTER DEFAULT PRIVILEGES IN SCHEMA finance_demo_gold
GRANT SELECT ON TABLES TO ROLE finance_analyst, ROLE finance_ops, ROLE finance_auditor;
ALTER DEFAULT PRIVILEGES IN SCHEMA finance_demo_audit
GRANT SELECT ON TABLES TO ROLE finance_auditor;

-- Allow finance_ops role to inherit all of the permissions from finance_analyst in case of changes
GRANT ROLE finance_analyst TO ROLE finance_ops;

-- Allow finance_auditor to inherit all of the permissions from finance_ops in case of changes
GRANT ROLE finance_ops TO ROLE finance_auditor;


   



/* ============================================================
   3) BRONZE: raw landing (finance_demo_bronze.raw_sales)
      - lineage columns: _ingest_ts, _source
      - demo PII-like columns: account_id/email/last4
   ============================================================ */
CREATE TABLE IF NOT EXISTS finance_demo_bronze.raw_sales
(
  -- tickit.sales-like columns
  salesid     INTEGER,
  listid      INTEGER,
  sellerid    INTEGER,
  buyerid     INTEGER,
  eventid     INTEGER,
  dateid      SMALLINT,
  qtysold     SMALLINT,
  pricepaid   DECIMAL(8,2),
  commission  DECIMAL(8,2),
  saletime    TIMESTAMP,

  -- pipeline enrichments
  currency    VARCHAR(3),
  region      VARCHAR(16),
  segment     VARCHAR(16),

  -- demo PII-like columns (for masking demos)
  account_id  VARCHAR(32),
  email       VARCHAR(100),
  last4       CHAR(4),

  -- lineage
  _ingest_ts  TIMESTAMP DEFAULT GETDATE(),
  _source     VARCHAR(64)
)
DISTSTYLE AUTO
SORTKEY AUTO;

/* ============================================================
   4) SILVER: validated + privacy (finance_demo_silver.transactions_clean)
      - filter invalid rows
      - standardize amounts/currencies
      - DDM on PII-like columns
      - RLS by region/segment and role
   ============================================================ */
CREATE TABLE IF NOT EXISTS finance_demo_silver.transactions_clean
(
  transaction_id  INTEGER,
  transaction_ts  TIMESTAMP,
  caldate         DATE,

  customer_id     INTEGER,
  merchant_id     INTEGER,   -- demo mapping: sellerid as merchant
  event_id        INTEGER,

  qty             SMALLINT,
  amount          DECIMAL(12,2),
  currency        VARCHAR(3),
  amount_usd      DECIMAL(12,2),
  commission      DECIMAL(12,2),
  

  region          VARCHAR(16),
  segment         VARCHAR(16),

  -- demo PII-like columns (masked via DDM)
  account_id      VARCHAR(32),
  email           VARCHAR(100),
  last4           CHAR(4),

  -- lineage passthrough
  _ingest_ts       TIMESTAMP,
  _source          VARCHAR(64)
)
DISTSTYLE AUTO
SORTKEY AUTO;

/* ============================================================
   5) DDM: masking policies + attachments (RUN ONCE)
   - CREATE MASKING POLICY syntax [4](https://docs.aws.amazon.com/redshift/latest/dg/r_CREATE_MASKING_POLICY.html)
   - ATTACH MASKING POLICY syntax [5](https://docs.aws.amazon.com/redshift/latest/dg/r_ATTACH_MASKING_POLICY.html)
   ============================================================ */

-- Create policies (idempotent supported by IF NOT EXISTS in CREATE MASKING POLICY) [4](https://docs.aws.amazon.com/redshift/latest/dg/r_CREATE_MASKING_POLICY.html)
CREATE MASKING POLICY mask_email_full
IF NOT EXISTS
WITH (v VARCHAR(100))
USING ('***@***'::VARCHAR(100));

CREATE MASKING POLICY mask_account_full
IF NOT EXISTS
WITH (v VARCHAR(32))
USING ('********'::VARCHAR(32));

CREATE MASKING POLICY mask_last4_full
IF NOT EXISTS
WITH (v CHAR(4))
USING ('XXXX'::CHAR(4));

-- Attach to roles (analyst + ops masked; auditor sees clear by default)
ATTACH MASKING POLICY mask_email_full
ON finance_demo_silver.transactions_clean (email)
TO ROLE finance_analyst PRIORITY 100;  -- syntax per docs [5](https://docs.aws.amazon.com/redshift/latest/dg/r_ATTACH_MASKING_POLICY.html)

ATTACH MASKING POLICY mask_email_full
ON finance_demo_silver.transactions_clean (email)
TO ROLE finance_ops PRIORITY 100;      -- syntax per docs [5](https://docs.aws.amazon.com/redshift/latest/dg/r_ATTACH_MASKING_POLICY.html)

ATTACH MASKING POLICY mask_account_full
ON finance_demo_silver.transactions_clean (account_id)
TO ROLE finance_analyst PRIORITY 100;  -- [5](https://docs.aws.amazon.com/redshift/latest/dg/r_ATTACH_MASKING_POLICY.html)

ATTACH MASKING POLICY mask_account_full
ON finance_demo_silver.transactions_clean (account_id)
TO ROLE finance_ops PRIORITY 100;      -- [5](https://docs.aws.amazon.com/redshift/latest/dg/r_ATTACH_MASKING_POLICY.html)

ATTACH MASKING POLICY mask_last4_full
ON finance_demo_silver.transactions_clean (last4)
TO ROLE finance_analyst PRIORITY 100;  -- [5](https://docs.aws.amazon.com/redshift/latest/dg/r_ATTACH_MASKING_POLICY.html)

ATTACH MASKING POLICY mask_last4_full
ON finance_demo_silver.transactions_clean (last4)
TO ROLE finance_ops PRIORITY 100;      -- [5](https://docs.aws.amazon.com/redshift/latest/dg/r_ATTACH_MASKING_POLICY.html)

/* ============================================================
   6) RLS: role-based region/segment policies (RUN ONCE)
   - CREATE RLS POLICY syntax [6](https://docs.aws.amazon.com/redshift/latest/dg/r_CREATE_RLS_POLICY.html)
   - ATTACH RLS POLICY syntax [7](https://docs.aws.amazon.com/redshift/latest/dg/r_ATTACH_RLS_POLICY.html)
   - Enable via ALTER TABLE ... ROW LEVEL SECURITY ON [8](https://docs.aws.amazon.com/redshift/latest/dg/r_ALTER_TABLE.html)
   ============================================================ */

-- Analyst: limited view (example: WEST/EAST and “non-GENERAL” segments)
CREATE RLS POLICY rls_finance_analyst
WITH (region VARCHAR(16), segment VARCHAR(16))
USING (
  region IN ('WEST','EAST')
  AND segment IN ('SPORTS','THEATRE','CONCERTS')
);  -- [6](https://docs.aws.amazon.com/redshift/latest/dg/r_CREATE_RLS_POLICY.html)

-- Ops: broader view (example: all regions, still only certain segments)
CREATE RLS POLICY rls_finance_ops
WITH (region VARCHAR(16), segment VARCHAR(16))
USING (
  region IN ('WEST','EAST','SOUTH','CENTRAL')
  AND segment IN ('SPORTS','THEATRE','CONCERTS','GENERAL')
);  -- [6](https://docs.aws.amazon.com/redshift/latest/dg/r_CREATE_RLS_POLICY.html)

-- Attach policies to the Silver table for each role
ATTACH RLS POLICY rls_finance_analyst
ON TABLE finance_demo_silver.transactions_clean
TO ROLE finance_analyst;  -- [7](https://docs.aws.amazon.com/redshift/latest/dg/r_ATTACH_RLS_POLICY.html)

ATTACH RLS POLICY rls_finance_ops
ON TABLE finance_demo_silver.transactions_clean
TO ROLE finance_ops;      -- [7](https://docs.aws.amazon.com/redshift/latest/dg/r_ATTACH_RLS_POLICY.html)

-- Turn RLS ON (OR allows union of multiple policies if you add more later) [8](https://docs.aws.amazon.com/redshift/latest/dg/r_ALTER_TABLE.html)
ALTER TABLE finance_demo_silver.transactions_clean
ROW LEVEL SECURITY ON CONJUNCTION TYPE OR;  -- [8](https://docs.aws.amazon.com/redshift/latest/dg/r_ALTER_TABLE.html)

/* ============================================================
   7) GOLD: analytics aggregates/views
   ============================================================ */

-- 7.1 customer_spending_daily
CREATE OR REPLACE VIEW finance_demo_gold.customer_spending_daily AS
SELECT
  caldate,
  customer_id,
  region,
  segment,
  COUNT(*)              AS txn_count,
  SUM(amount_usd)       AS spend_usd,
  AVG(amount_usd)       AS avg_txn_usd
FROM finance_demo_silver.transactions_clean
GROUP BY 1,2,3,4;

-- 7.2 merchant_risk_signals (simple heuristics)
CREATE OR REPLACE VIEW finance_demo_gold.merchant_risk_signals AS
SELECT
  caldate,
  merchant_id,
  region,
  COUNT(*)                                    AS txn_count,
  SUM(amount_usd)                              AS volume_usd,
  AVG(amount_usd)                              AS avg_ticket_usd,
  SUM(CASE WHEN amount_usd >= 500 THEN 1 ELSE 0 END)::DECIMAL(18,4)
    / NULLIF(COUNT(*),0)                       AS pct_high_value,
  AVG(CASE WHEN qty >= 5 THEN 1 ELSE 0 END)    AS pct_bulk_qty
FROM finance_demo_silver.transactions_clean
GROUP BY 1,2,3;

-- 7.3 transaction_risk_scores (lightweight scoring)
CREATE OR REPLACE VIEW finance_demo_gold.transaction_risk_scores AS
SELECT
  t.*,
  LEAST(
    100,
    /* amount component */
    (CASE
      WHEN amount_usd >= 800 THEN 55
      WHEN amount_usd >= 500 THEN 40
      WHEN amount_usd >= 200 THEN 20
      ELSE 5
     END)
    +
    /* quantity component */
    (CASE
      WHEN qty >= 8 THEN 25
      WHEN qty >= 5 THEN 15
      WHEN qty >= 2 THEN 5
      ELSE 0
     END)
    +
    /* commission-rate component */
    (CASE
      WHEN (commission / NULLIF(amount,0)) > 0.20 THEN 15
      WHEN (commission / NULLIF(amount,0)) > 0.15 THEN 10
      ELSE 0
     END)
  ) AS risk_score,
  CASE
    WHEN LEAST(
          100,
          (CASE WHEN amount_usd >= 800 THEN 55 WHEN amount_usd >= 500 THEN 40 WHEN amount_usd >= 200 THEN 20 ELSE 5 END)
          + (CASE WHEN qty >= 8 THEN 25 WHEN qty >= 5 THEN 15 WHEN qty >= 2 THEN 5 ELSE 0 END)
          + (CASE WHEN (commission / NULLIF(amount,0)) > 0.20 THEN 15 WHEN (commission / NULLIF(amount,0)) > 0.15 THEN 10 ELSE 0 END)
        ) >= 70 THEN 'HIGH'
    WHEN LEAST(
          100,
          (CASE WHEN amount_usd >= 800 THEN 55 WHEN amount_usd >= 500 THEN 40 WHEN amount_usd >= 200 THEN 20 ELSE 5 END)
          + (CASE WHEN qty >= 8 THEN 25 WHEN qty >= 5 THEN 15 WHEN qty >= 2 THEN 5 ELSE 0 END)
          + (CASE WHEN (commission / NULLIF(amount,0)) > 0.20 THEN 15 WHEN (commission / NULLIF(amount,0)) > 0.15 THEN 10 ELSE 0 END)
        ) >= 40 THEN 'MEDIUM'
    ELSE 'LOW'
  END AS risk_band
FROM finance_demo_silver.transactions_clean t;

/* ============================================================
   8) AUDIT & COMPLIANCE: pipeline run logs
   - “Simple, native replacement for DLT logs”
   ============================================================ */
CREATE TABLE IF NOT EXISTS finance_demo_audit.pipeline_runs
(
  run_id                      BIGINT IDENTITY(1,1),
  run_uuid                    VARCHAR(36),
  run_start_ts                TIMESTAMP,
  run_end_ts                  TIMESTAMP,
  status                      VARCHAR(16),
  source                      VARCHAR(64),

  bronze_rows                 BIGINT,
  silver_rows                 BIGINT,
  gold_customer_daily_rows    BIGINT,
  gold_merchant_risk_rows     BIGINT,
  gold_txn_risk_rows          BIGINT,

  ddm_version                 VARCHAR(32),
  rls_version                 VARCHAR(32),
  transform_version           VARCHAR(32),

  notes                       VARCHAR(256)
)
DISTSTYLE AUTO
SORTKEY AUTO;





/* ============================================================
   9) ON-DEMAND RUN: stored procedure sp_run_pipeline()
   - CALL finance_demo_audit.sp_run_pipeline('tickit');
   ============================================================ */

CREATE OR REPLACE PROCEDURE finance_demo_audit.sp_run_pipeline(p_source VARCHAR)
LANGUAGE plpgsql
AS $$
DECLARE
  v_run_id  BIGINT;
  v_run_uuid VARCHAR(36);
  v_bronze  BIGINT;
  v_silver  BIGINT;
  v_gold1   BIGINT;
  v_gold2   BIGINT;
  v_gold3   BIGINT;
BEGIN

  v_run_uuid := md5(random()::varchar || getdate()::varchar);

  INSERT INTO finance_demo_audit.pipeline_runs
    (run_start_ts, status, source, ddm_version, rls_version, transform_version, run_uuid)
  VALUES
    (GETDATE(), 'RUNNING', p_source, 'ddm_v1', 'rls_v1', 'transform_v1', v_run_uuid);

  SELECT run_id
    INTO v_run_id
  FROM finance_demo_audit.pipeline_runs
  WHERE run_uuid = v_run_uuid;

  /* ---------------------------
     BRONZE refresh load
     NOTE: TRUNCATE implicitly commits in Redshift and can't run if caller wrapped CALL in BEGIN..COMMIT
     --------------------------- */
  TRUNCATE TABLE finance_demo_bronze.raw_sales;

  INSERT INTO finance_demo_bronze.raw_sales
  (
    salesid, listid, sellerid, buyerid, eventid, dateid, qtysold,
    pricepaid, commission, saletime,
    currency, region, segment,
    account_id, email, last4,
    _ingest_ts, _source
  )
  SELECT
    s.salesid, s.listid, s.sellerid, s.buyerid, s.eventid, s.dateid, s.qtysold,
    s.pricepaid, s.commission, s.saletime,
    'USD' AS currency,
    CASE
      WHEN u.state IN ('CA','OR','WA','NV','AZ','UT','CO','ID','MT','WY','NM') THEN 'WEST'
      WHEN u.state IN ('NY','NJ','MA','PA','CT','RI','VT','NH','ME','MD','DC','VA','NC','SC','GA','FL') THEN 'EAST'
      WHEN u.state IN ('TX','OK','LA','AR') THEN 'SOUTH'
      ELSE 'CENTRAL'
    END AS region,
    CASE
      WHEN u.likesports   THEN 'SPORTS'
      WHEN u.liketheatre  THEN 'THEATRE'
      WHEN u.likeconcerts THEN 'CONCERTS'
      ELSE 'GENERAL'
    END AS segment,
    ('ACC' || LPAD(u.userid::VARCHAR(16), 10, '0')) AS account_id,
    u.email,
    RIGHT(u.phone, 4) AS last4,
    GETDATE() AS _ingest_ts,
    'tickit.sales+tickit.users' AS _source
  FROM tickit.sales s
  JOIN tickit.users u
    ON s.buyerid = u.userid;

  GET DIAGNOSTICS v_bronze = ROW_COUNT;

  /* ---------------------------
     SILVER refresh load
     --------------------------- */
  TRUNCATE TABLE finance_demo_silver.transactions_clean;

  INSERT INTO finance_demo_silver.transactions_clean
(
  transaction_id, transaction_ts, caldate,
  customer_id, merchant_id, event_id,
  qty, amount, currency, amount_usd, commission,
  region, segment,
  account_id, email, last4,
  _ingest_ts, _source
)
SELECT
  r.salesid        AS transaction_id,
  r.saletime       AS transaction_ts,
  d.caldate        AS caldate,

  r.buyerid        AS customer_id,
  r.sellerid       AS merchant_id,
  r.eventid        AS event_id,

  r.qtysold        AS qty,
  r.pricepaid      AS amount,
  UPPER(r.currency) AS currency,
  CASE
    WHEN UPPER(r.currency) = 'USD' THEN r.pricepaid
    ELSE r.pricepaid     -- placeholder until FX table exists
  END                 AS amount_usd,
  r.commission      AS commission,

  r.region,
  r.segment,

  r.account_id,
  r.email,
  r.last4,

  r._ingest_ts,
  r._source
FROM finance_demo_bronze.raw_sales r
LEFT JOIN tickit.date d
  ON r.dateid = d.dateid
WHERE
  r.salesid  IS NOT NULL
  AND r.buyerid IS NOT NULL
  AND r.sellerid IS NOT NULL
  AND r.qtysold  > 0
  AND r.pricepaid > 0
  AND r.currency IS NOT NULL
  AND LENGTH(TRIM(r.currency)) = 3;


  GET DIAGNOSTICS v_silver = ROW_COUNT;

  /* ---------------------------
     GOLD row counts (views)
     --------------------------- */
  SELECT COUNT(*) INTO v_gold1 FROM finance_demo_gold.customer_spending_daily;
  SELECT COUNT(*) INTO v_gold2 FROM finance_demo_gold.merchant_risk_signals;
  SELECT COUNT(*) INTO v_gold3 FROM finance_demo_gold.transaction_risk_scores;

  UPDATE finance_demo_audit.pipeline_runs
  SET
    run_end_ts               = GETDATE(),
    status                   = 'SUCCESS',
    bronze_rows              = v_bronze,
    silver_rows              = v_silver,
    gold_customer_daily_rows = v_gold1,
    gold_merchant_risk_rows  = v_gold2,
    gold_txn_risk_rows       = v_gold3
  WHERE run_id = v_run_id;

EXCEPTION WHEN OTHERS THEN
  -- Best effort to mark failed run (if we successfully inserted the run row)
  IF v_run_id IS NOT NULL THEN
    UPDATE finance_demo_audit.pipeline_runs
    SET
      run_end_ts = GETDATE(),
      status     = 'FAILED',
      notes      = LEFT(SQLERRM, 256)
    WHERE run_id = v_run_id;
  END IF;

  -- Redshift re-throws exceptions after the EXCEPTION block in default behavior; raising keeps a clean message
  RAISE EXCEPTION 'sp_run_pipeline failed (run_id=%): %', v_run_id, SQLERRM;
END;
$$;


