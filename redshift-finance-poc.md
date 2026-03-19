# Finance‑style Transaction Exploration & “Risk Scoring” on Amazon Redshift Serverless (trial‑credit‑optimized)


---

## Key constraints to design around
- The **$300 Redshift Serverless trial credit** is **only for Redshift Serverless “compute and usage”** and is **independent** from AWS Free Tier.
- **Storage is billed separately** (Redshift Managed Storage), and **ML training can incur separate cost** (SageMaker).
- Querying S3 formats via Spectrum and concurrency scaling are included in Serverless billing, but you still pay for non‑Redshift services like S3 storage/requests if you use them.

---

## POC Goal
Demonstrate an end‑to‑end analytics pipeline with privacy controls (PII masking + row‑level access), Bronze/Silver/Gold modeling, lightweight “risk scoring,” and dashboards—**using primarily Redshift Serverless** and **free tooling** around it.

---

## POC Creation
The step by step guide to creating the different components of the POC may be found here: [Step by Step Guide](finance-poc-instructions.md)

---

## 1) Workspace / Environment Setup (Minimal Cost)

### 1.1 Redshift Serverless
- Create a **Redshift Serverless workgroup + namespace** using the **$300 trial**.
- Create the workgroup with a **base compute capacity of 4 PTUs** and a **maximum compute capacity of 8 PTUs**

### 1.2 Query Editor v2 = free “workspace UI”
Use **Amazon Redshift Query Editor v2** for:
- SQL notebooks (with Markdown)
- Saved queries and collaboration
- In‑place charts/visualizations and exports

### 1.3 Database layout (Bronze/Silver/Gold)
Create schemas:
- `finance_demo_bronze`
- `finance_demo_silver`
- `finance_demo_gold`
- `finance_demo_audit`

### 1.4 Governance & Privacy (native Redshift)
- **Dynamic Data Masking (DDM)**: mask PII at query time via masking policies.
- **Row‑Level Security (RLS)**: restrict rows by user/role.

**POC simplification**
- Roles: `finance_analyst`, `finance_ops`, `finance_auditor`
- DDM on PII‑like columns
- RLS by region/segment (auditor can see all)

---

## 2) Data: Small, Cheap, and Built‑In

### Use the TICKIT sample dataset
- Small sample data (fact tables < ~200k rows)
- Map to finance semantics:
  - `sales` → transactions
  - `users` → customers
  - `event/venue/date` → merchant/channel/time

**Why**
- Demonstrates ingestion, modeling, and analytics without large storage costs.

**Loading**
- Use Query Editor v2 “Load data” or SQL `COPY`.
- If S3 is needed, keep objects tiny.

---

## 3) Data Pipeline (Bronze → Silver → Gold)

### 3.1 Bronze (raw landing)
- `finance_demo_bronze.raw_sales`
- Add lineage:
  - `_ingest_ts`
  - `_source`
- Add demo PII‑like columns (account/email/last4) for masking demos.

### 3.2 Silver (validated + privacy)
- `finance_demo_silver.transactions_clean`
  - Filter invalid rows
  - Standardize amounts/currencies
- Apply **DDM** to PII‑like columns.
- Apply **RLS** by region/segment and role.

### 3.3 Gold (analytics)
Create small aggregates/views:
- `customer_spending_daily`
- `merchant_risk_signals`
- `transaction_risk_scores`

**Scheduling**
- Run **on‑demand** via a single SQL notebook/script (cheapest).

### 3.4 Audit & compliance
- `finance_demo_audit.pipeline_runs`
  - Run time, row counts, policy version strings


---

## 4) “ML & AI” (Low Cost)

### 4.1 Default: SQL‑only risk scoring
- Transparent, auditable SQL rules:
  - Amount thresholds
  - Frequency spikes
  - Rolling baselines (e.g., 7‑day deviations)

No extra services or costs beyond Redshift compute.

### 4.2 Optional: Redshift ML (controlled)
- Uses **SageMaker for training** (extra cost).
- If used:
  - Tiny datasets
  - Set `MAX_CELLS` and `MAX_RUNTIME`
- Inference runs inside Redshift as a SQL function.

### 4.3 “AI insights” 
- Use Query Editor v2 notebooks + Markdown templates
- Auto‑generated narrative summaries from SQL outputs
- Optional Amazon Q only if available at no cost

---

## 5) Dashboards & Visualization (Query Editor Charts)

- Build KPI queries on Gold tables
- Use Query Editor v2 **Chart** toggle
- Save/share notebooks as dashboards

---

## 6) Supporting Services (Free Tier / Cheapest Options)

- **Avoid extra services** unless necessary.
- **S3** only for tiny staging files.
- **Glue Data Catalog** only if you need external tables:
  - First **1M objects + 1M requests free**.
- Track usage via **AWS Free Tier API** or Budgets.

---

## 7) Cost Guardrails Checklist

1. Use the **$300 Redshift Serverless trial** intentionally (90‑day window).
2. Keep datasets **small** to limit storage charges.
3. Avoid ML training unless needed; cap runtime/cells if used.
4. Use **Query Editor v2** instead of paid BI tools.
5. Delete unused objects and stop querying when idle.

---

## Deliverable POC Scope

### Must‑have (fully Redshift‑native)
- Bronze/Silver/Gold schemas
- DDM on PII‑like columns
- RLS by role/segment
- Gold KPIs + Query Editor v2 dashboard
- Audit table for pipeline runs

---


