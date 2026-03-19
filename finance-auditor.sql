-- Create IAM-mapped database user (run once)
CREATE USER "IAM:finance_auditor"
WITH PASSWORD DISABLE;

-- Allow Schema access to default DB
GRANT USAGE ON SCHEMA public TO "IAM:finance_auditor";

-- Allow read access to default DB
GRANT SELECT ON ALL TABLES IN SCHEMA public
TO "IAM:finance_auditor";

-- Allow for future changes
ALTER DEFAULT PRIVILEGES IN SCHEMA public
GRANT SELECT ON TABLES TO "IAM:finance_auditor";

-- Grant the role for the user on finance demo schemas
GRANT ROLE finance_auditor TO "IAM:finance_auditor";
