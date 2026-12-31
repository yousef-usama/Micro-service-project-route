DO $$ BEGIN CREATE ROLE metrics; EXCEPTION WHEN duplicate_object THEN NULL; END $$;
\set password `cat /run/secrets/metrics_password`
ALTER ROLE metrics WITH LOGIN PASSWORD :'password' CONNECTION LIMIT 12;
ALTER ROLE metrics SET default_transaction_read_only = on;
ALTER ROLE metrics SET statement_timeout = '5s';
