-- Run with psql -X -v ON_ERROR_STOP=1 against an empty disposable database only.
BEGIN;
CREATE TEMP TABLE demo_entries(request_id text PRIMARY KEY, delta bigint NOT NULL);
INSERT INTO demo_entries VALUES ('open',1500000),('rent',-600000),('plan',-220000),('essentials',-300000);
SAVEPOINT before_expense;
INSERT INTO demo_entries VALUES ('retry',-35000);
INSERT INTO demo_entries VALUES ('retry',-35000) ON CONFLICT DO NOTHING;
DO $$ BEGIN
 IF (SELECT SUM(delta)-100000 FROM demo_entries) <> 245000 THEN RAISE EXCEPTION 'retry mismatch'; END IF;
END $$;
ROLLBACK TO before_expense;
DO $$ BEGIN
 IF (SELECT SUM(delta)-100000 FROM demo_entries) <> 280000 THEN RAISE EXCEPTION 'rollback mismatch'; END IF;
END $$;
ROLLBACK;
