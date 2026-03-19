# Amazon Redshift Serverless POC - Finance Demonstration - Step by step instructions

---

## 1) Workspace / Environment Setup (Minimal Cost)

### 1.1 Redshift Serverless
- Create a **Redshift Serverless workgroup + namespace** using the **$300 trial**.
- Create the workgroup with a **base compute capacity of 4 PTUs** and a **maximum compute capacity of 8 PTUs** (Right-sizing the capacity to the workload will allow efficient use of the trial credits).
- These steps are covered in the getting started tutorial here: [AWS Getting Started Guide for Redshift Serverless — step‑by‑step intro + $300 trial](https://skillbuilder.aws/learn/U6RG471X6Z/amazon-redshift-getting-started/DXQWFPZ1TU) (Remember to adjust the base compute capacity and maximum compute capacity accordingly).
- Once you are familiar with the creation of the **Redshift Serverless workgroup + namespace**, you can also use the cloud formation template here: [See the poc cloud formation template](redshift-poc-cf.yaml) (**Please note:** The Subnet and SG parameters are optional and if you do not specify them, the default Subnets and SGs in the AWS Region will be used)

### 1.2 Database and Data pipeline creation
- Use the **TICKIT** sample dataset (fact tables < ~200k rows) by activating it using the folder icon next to the dataset as shown in the tutorial above. **This step is mandatory and must be done before carrying out any of the steps below.**
- Run the following sql file [Finance demo database and pipeline creation](redshift-finance-demo.sql) to create the database and the stored procedure for the pipeline. (**Please note:** The sql file is a single script for one shot execution but could also be split up in a notebook for step by step execution).
- Call the stored procedure to load the data using the following command: **CALL finance_demo_audit.sp_run_pipeline('tickit');**

### 1.3 Initial Dashboards & Visualization Creation (as admin user)
- An example notebook is included here: [Finance Demo - Gold Layer Notebook](Finance%20Demo%20%E2%80%93%20Gold%20KPIs%20%26%20Risk%20Dashboard.ipynb)
- You can use parameters for re-runing dashboard KPIs for different windows without editing SQL. **Use these consistently in KPI cells:** ${start_date} (e.g., 2008-01-01), ${end_date} (e.g., 2008-04-30)
- You may then use the Chart toggle in the results view to create visualizations.
- **Pitfall-aware notes (applied to this notebook):**
  - The KPIs are Gold-first and aggregation-first, reducing scan costs and avoiding “slow dashboard” behavior.
  - Drilldown queries limit rows **(LIMIT 200/25/50)** to keep notebook results light and chart rendering responsive.
  - By default, drilldowns avoid selecting email/last4/account_id to align with the privacy controls; if you do include them, DDM should mask based on your policies at query time (this can be tested later by creating the finance_analyst, finance_ops and finance_auditor users).

---

# 2) Governance & Privacy (native Redshift)

### 2.1 IAM Groups and Users
- The most reccommendable way to test native Redshift Governance and Privacy is using AWS IAM Groups and Users as this is closest to an Enterprise environment structure.
- Create 3 IAM groups  `finance_analyst`, `finance_ops`, `finance_auditor` and give each group the following IAM policies (**Please note:** In this case we are giving all 3 groups the same policies but this can be fine tuned later):
  - [AmazonRedshiftReadOnlyAccess](https://docs.aws.amazon.com/aws-managed-policy/latest/reference/AmazonRedshiftReadOnlyAccess.html)
  - [AmazonRedshiftQueryEditorV2ReadWriteSharing](https://docs.aws.amazon.com/aws-managed-policy/latest/reference/AmazonRedshiftQueryEditorV2ReadWriteSharing.html)
  - [Add this file as a custom inline policy. This can also be fine tuned later](finance-user-permissions.json)
- Create 3 IAM users `finance_analyst`, `finance_ops`, `finance_auditor` and assign them to the relevant groups. Give the users console access which will give them access to the Query Editor and allowing viewing of statistics in the Amazon Redshift Console. This allows the testing of Goverance and Privacy independently for each user role.

### 2.2 Redshift Roles and Users
- The initial SQL environment creation script [Finance demo database and pipeline creation](redshift-finance-demo.sql)  has already created roles and given permission to select on the necessary tables, also enforcing certain **Dynamic Data Masking (DDM) rules**: that mask PII at query time via masking policies and **Row‑Level Security (RLS) rules**: that restrict rows by user/role.
- It is now necessary to create a Redshift user linked to the AWS IAM user as the admin user. This can be done using the following sql scripts:
   -  [Finance Analyst User Creation Script](finance-analyst.sql) 
   -  [Finance Ops User Creation Script](finance-ops.sql)
   -  [Finance Auditor User Creation Script](finance-auditor.sql)

### 2.3 Dashboards & Visualization Creation (as specific user role)
- The example notebook [Finance Demo - Gold Layer Notebook](Finance%20Demo%20%E2%80%93%20Gold%20KPIs%20%26%20Risk%20Dashboard.ipynb) can now be used to test the user experience for each user role and how the native Reshift Governance and Privacy allows different user accesses and permisions. Logout of the console as the admin user and test by logging in as each of the different IAM users.

