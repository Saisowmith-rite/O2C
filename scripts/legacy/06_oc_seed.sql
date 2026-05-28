--==============================================================
-- 06_oc_seed.sql
-- OC Volume Billing -- Minimal seed data for smoke test
-- Idempotent: each INSERT is guarded by MERGE / NOT EXISTS.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/7] Seed Customer Groups
PROMPT ============================================================

MERGE INTO oc_customer_group cg
USING (SELECT 'Tata' group_name FROM dual
       UNION ALL
       SELECT 'Amazon' FROM dual
       UNION ALL
       SELECT 'Wipro' FROM dual) s
ON (UPPER(cg.group_name) = UPPER(s.group_name))
WHEN NOT MATCHED THEN
  INSERT (group_name, status, created_by)
  VALUES (s.group_name, 'Active', 'SEED');


PROMPT ============================================================
PROMPT [2/7] Seed Customers
PROMPT ============================================================

-- Insert customers under their groups
DECLARE
  PROCEDURE seed_cust(p_group VARCHAR2, p_name VARCHAR2) IS
    l_gid NUMBER;
  BEGIN
    SELECT group_id INTO l_gid FROM oc_customer_group WHERE UPPER(group_name) = UPPER(p_group);
    MERGE INTO oc_customer c
    USING (SELECT l_gid gid, p_name cname FROM dual) s
    ON (c.group_id = s.gid AND UPPER(c.customer_name) = UPPER(s.cname))
    WHEN NOT MATCHED THEN
      INSERT (group_id, customer_name, status, created_by)
      VALUES (s.gid, s.cname, 'Active', 'SEED');
  END;
BEGIN
  seed_cust('Tata',   'Tata Motors');
  seed_cust('Tata',   'Tata Consultancy Services');
  seed_cust('Amazon', 'Amazon Web Services');
  seed_cust('Amazon', 'Amazon Retail');
  seed_cust('Wipro',  'Wipro Technologies');
END;
/


PROMPT ============================================================
PROMPT [3/7] Seed Countries
PROMPT ============================================================

MERGE INTO oc_country ct
USING (SELECT 'Asia'     cont, 'India'          cname, 'IND' ccode FROM dual UNION ALL
       SELECT 'Americas', 'United States',       'USA' FROM dual UNION ALL
       SELECT 'Europe',   'United Kingdom',      'GBR' FROM dual UNION ALL
       SELECT 'Asia',     'Japan',               'JPN' FROM dual UNION ALL
       SELECT 'Europe',   'Germany',             'DEU' FROM dual) s
ON (ct.country_code = s.ccode)
WHEN NOT MATCHED THEN
  INSERT (continent, country_name, country_code, status, created_by)
  VALUES (s.cont, s.cname, s.ccode, 'Active', 'SEED');


PROMPT ============================================================
PROMPT [4/7] Seed Currencies
PROMPT ============================================================

DECLARE
  PROCEDURE seed_curr(p_ccode CHAR, p_curr VARCHAR2) IS
    l_cid NUMBER;
  BEGIN
    SELECT country_id INTO l_cid FROM oc_country WHERE country_code = p_ccode;
    MERGE INTO oc_currency cu
    USING (SELECT l_cid cid, p_curr curr FROM dual) s
    ON (cu.country_id = s.cid AND UPPER(cu.currency_code) = UPPER(s.curr))
    WHEN NOT MATCHED THEN
      INSERT (country_id, currency_code, status, created_by)
      VALUES (s.cid, s.curr, 'Active', 'SEED');
  END;
BEGIN
  seed_curr('IND', 'INR');
  seed_curr('USA', 'USD');
  seed_curr('GBR', 'GBP');
  seed_curr('JPN', 'JPY');
  seed_curr('DEU', 'EUR');
END;
/


PROMPT ============================================================
PROMPT [5/7] Seed Conversion Factor (USD -> INR)
PROMPT ============================================================

DECLARE
  l_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_cnt FROM oc_conversion_factor
   WHERE currency_from = 'USD' AND currency_to = 'INR';
  IF l_cnt = 0 THEN
    INSERT INTO oc_conversion_factor (
      currency_from, currency_to, multiplier_rate,
      effective_start_date, status, created_by)
    VALUES ('USD', 'INR', 83.500000, DATE '2026-01-01', 'Active', 'SEED');
  END IF;
END;
/


PROMPT ============================================================
PROMPT [6/7] Seed Catalogue Items & Units
PROMPT ============================================================

MERGE INTO oc_catalogue_item ci
USING (SELECT 'Emails'                 iname, 'Number of Emails processed'         descr FROM dual UNION ALL
       SELECT 'Voice Calls',           'Number of Voice Calls handled'              FROM dual UNION ALL
       SELECT 'Transactions Processed','Count of completed transactions'            FROM dual UNION ALL
       SELECT 'Invoices Processed',    'Count of invoices processed end-to-end'     FROM dual UNION ALL
       SELECT 'Tickets Resolved',      'Count of support tickets closed'            FROM dual) s
ON (UPPER(ci.item_name) = UPPER(s.iname))
WHEN NOT MATCHED THEN
  INSERT (item_name, description, status, created_by)
  VALUES (s.iname, s.descr, 'Active', 'SEED');

MERGE INTO oc_catalogue_unit cu
USING (SELECT 'Per Email'        uname, 'One email unit'              descr FROM dual UNION ALL
       SELECT 'Per Minute',      'Per minute of call'                  FROM dual UNION ALL
       SELECT 'Per Transaction', 'Per-transaction unit'                FROM dual UNION ALL
       SELECT 'Per Invoice',     'Per-invoice unit'                    FROM dual UNION ALL
       SELECT 'Per Ticket',      'Per-ticket unit'                     FROM dual UNION ALL
       SELECT 'Per Hour',        'Number of hours consumed'            FROM dual) s
ON (UPPER(cu.unit_name) = UPPER(s.uname))
WHEN NOT MATCHED THEN
  INSERT (unit_name, description, status, created_by)
  VALUES (s.uname, s.descr, 'Active', 'SEED');


PROMPT ============================================================
PROMPT [7/7] Seed Sample Project
PROMPT ============================================================

DECLARE
  l_cust NUMBER;
  l_cnt  NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_cnt FROM oc_project WHERE project_number = 'PRJ-OC-0001';
  IF l_cnt = 0 THEN
    SELECT MIN(customer_id) INTO l_cust FROM oc_customer;
    IF l_cust IS NULL THEN
      DBMS_OUTPUT.PUT_LINE('  SKIP -- no rows in OC_CUSTOMER yet.');
    ELSE
      INSERT INTO oc_project (
        project_number, project_name, customer_id, status, created_by)
      VALUES ('PRJ-OC-0001', 'OC Smoke Test Project', l_cust, 'Active', 'SEED');
      DBMS_OUTPUT.PUT_LINE('  Created project PRJ-OC-0001 for customer ' || l_cust);
    END IF;
  END IF;
END;
/

COMMIT;

PROMPT ============================================================
PROMPT Seed summary
PROMPT ============================================================
SELECT 'customer_groups' label, COUNT(*) cnt FROM oc_customer_group WHERE status='Active'
UNION ALL SELECT 'customers',     COUNT(*) FROM oc_customer        WHERE status='Active'
UNION ALL SELECT 'countries',     COUNT(*) FROM oc_country          WHERE status='Active'
UNION ALL SELECT 'currencies',    COUNT(*) FROM oc_currency         WHERE status='Active'
UNION ALL SELECT 'conv_factors',  COUNT(*) FROM oc_conversion_factor WHERE status='Active'
UNION ALL SELECT 'items',         COUNT(*) FROM oc_catalogue_item   WHERE status='Active'
UNION ALL SELECT 'units',         COUNT(*) FROM oc_catalogue_unit   WHERE status='Active'
UNION ALL SELECT 'projects',      COUNT(*) FROM oc_project          WHERE status='Active';

PROMPT >> 06_oc_seed.sql complete.

--==============================================================
-- Rollback (commented).
--==============================================================
-- DELETE FROM oc_project            WHERE created_by = 'SEED';
-- DELETE FROM oc_conversion_factor  WHERE created_by = 'SEED';
-- DELETE FROM oc_catalogue_unit     WHERE created_by = 'SEED';
-- DELETE FROM oc_catalogue_item     WHERE created_by = 'SEED';
-- DELETE FROM oc_currency           WHERE created_by = 'SEED';
-- DELETE FROM oc_country            WHERE created_by = 'SEED';
-- DELETE FROM oc_customer           WHERE created_by = 'SEED';
-- DELETE FROM oc_customer_group     WHERE created_by = 'SEED';
-- COMMIT;
