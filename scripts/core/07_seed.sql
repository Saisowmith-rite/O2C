--==============================================================
-- core/07_seed.sql
-- O2C Platform — Seed Data
--
-- Seeds: Customer Groups, Customers (with codes), Countries,
--        Currencies, Conversion Factor, Catalogue Items/Units,
--        Sample Project
--
-- Idempotent: guarded by MERGE / NOT EXISTS.
-- Depends on: core/01-03
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/7] Customer Groups
PROMPT ============================================================

MERGE INTO oc_customer_group cg
USING (SELECT 'Tata'   group_name FROM dual UNION ALL
       SELECT 'Amazon' FROM dual UNION ALL
       SELECT 'Wipro'  FROM dual) s
ON (UPPER(cg.group_name) = UPPER(s.group_name))
WHEN NOT MATCHED THEN
  INSERT (group_name, status, created_by)
  VALUES (s.group_name, 'Active', 'SEED');


PROMPT ============================================================
PROMPT [2/7] Customers
PROMPT ============================================================

DECLARE
  PROCEDURE seed_cust(
    p_group VARCHAR2,
    p_name  VARCHAR2,
    p_code  VARCHAR2
  ) IS
    l_gid NUMBER;
  BEGIN
    SELECT group_id INTO l_gid
      FROM oc_customer_group
     WHERE UPPER(group_name) = UPPER(p_group);

    MERGE INTO oc_customer c
    USING (SELECT l_gid gid, p_name cname, p_code ccode FROM dual) s
    ON (c.customer_code = s.ccode)
    WHEN NOT MATCHED THEN
      INSERT (group_id, customer_name, customer_code, status, created_by)
      VALUES (s.gid, s.cname, s.ccode, 'Active', 'SEED');
  END;
BEGIN
  seed_cust('Tata',   'Tata Motors',                'TATA-MOT');
  seed_cust('Tata',   'Tata Consultancy Services',  'TATA-TCS');
  seed_cust('Amazon', 'Amazon Web Services',         'AMZN-AWS');
  seed_cust('Amazon', 'Amazon Retail',               'AMZN-RET');
  seed_cust('Wipro',  'Wipro Technologies',          'WIPR-TEC');
END;
/


PROMPT ============================================================
PROMPT [3/7] Countries
PROMPT ============================================================

MERGE INTO oc_country ct
USING (SELECT 'Asia'      cont, 'India'          cname, 'IND' ccode FROM dual UNION ALL
       SELECT 'Americas',       'United States',         'USA'        FROM dual UNION ALL
       SELECT 'Europe',         'United Kingdom',        'GBR'        FROM dual UNION ALL
       SELECT 'Asia',           'Japan',                 'JPN'        FROM dual UNION ALL
       SELECT 'Europe',         'Germany',               'DEU'        FROM dual UNION ALL
       SELECT 'Oceania',        'Australia',             'AUS'        FROM dual) s
ON (ct.country_code = s.ccode)
WHEN NOT MATCHED THEN
  INSERT (continent, country_name, country_code, status, created_by)
  VALUES (s.cont, s.cname, s.ccode, 'Active', 'SEED');


PROMPT ============================================================
PROMPT [4/7] Currencies
PROMPT ============================================================

DECLARE
  PROCEDURE seed_curr(p_ccode CHAR, p_curr VARCHAR2) IS
    l_cid NUMBER;
  BEGIN
    SELECT country_id INTO l_cid FROM oc_country WHERE country_code = p_ccode;
    MERGE INTO oc_currency cu
    USING (SELECT l_cid cid, p_curr curr FROM dual) s
    ON (UPPER(cu.currency_code) = UPPER(s.curr))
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
  seed_curr('AUS', 'AUD');
END;
/


PROMPT ============================================================
PROMPT [5/7] Conversion Factor (USD -> INR reference rate)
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
PROMPT [6/7] Catalogue Items and Units  (Volume Billing)
PROMPT ============================================================

MERGE INTO oc_catalogue_item ci
USING (SELECT 'Emails'                  iname, 'Number of emails processed'         descr FROM dual UNION ALL
       SELECT 'Voice Calls',            'Number of voice calls handled'              FROM dual UNION ALL
       SELECT 'Transactions Processed', 'Count of completed transactions'            FROM dual UNION ALL
       SELECT 'Invoices Processed',     'Count of invoices processed end-to-end'     FROM dual UNION ALL
       SELECT 'Tickets Resolved',       'Count of support tickets closed'            FROM dual) s
ON (UPPER(ci.item_name) = UPPER(s.iname))
WHEN NOT MATCHED THEN
  INSERT (item_name, description, status, created_by)
  VALUES (s.iname, s.descr, 'Active', 'SEED');

MERGE INTO oc_catalogue_unit cu
USING (SELECT 'Per Email'        uname, 'One email unit'          descr FROM dual UNION ALL
       SELECT 'Per Minute',      'Per minute of call'              FROM dual UNION ALL
       SELECT 'Per Transaction', 'Per-transaction unit'            FROM dual UNION ALL
       SELECT 'Per Invoice',     'Per-invoice unit'                FROM dual UNION ALL
       SELECT 'Per Ticket',      'Per-ticket unit'                 FROM dual UNION ALL
       SELECT 'Per Hour',        'Number of hours consumed'        FROM dual) s
ON (UPPER(cu.unit_name) = UPPER(s.uname))
WHEN NOT MATCHED THEN
  INSERT (unit_name, description, status, created_by)
  VALUES (s.uname, s.descr, 'Active', 'SEED');

MERGE INTO oc_item_grouping ig
USING (SELECT 'AMS'           grouping_name, 'Application Management Services' descr FROM dual UNION ALL
       SELECT 'IMS',          'Infrastructure Management Services'                  FROM dual UNION ALL
       SELECT 'BPOS',         'Business Process Outsourcing Services'               FROM dual UNION ALL
       SELECT 'Manufacturing','Manufacturing'                                       FROM dual) s
ON (UPPER(ig.grouping_name) = UPPER(s.grouping_name))
WHEN NOT MATCHED THEN
  INSERT (grouping_name, description, status, created_by)
  VALUES (s.grouping_name, s.descr, 'Active', 'SEED');


PROMPT ============================================================
PROMPT [7/7] Sample Project
PROMPT ============================================================

DECLARE
  l_cust NUMBER;
  l_cnt  NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_cnt FROM oc_project WHERE project_number = 'PRJ-OC-0001';
  IF l_cnt = 0 THEN
    SELECT MIN(customer_id) INTO l_cust FROM oc_customer;
    IF l_cust IS NULL THEN
      DBMS_OUTPUT.PUT_LINE('  SKIP: no customers seeded yet.');
    ELSE
      INSERT INTO oc_project (project_number, project_name, customer_id, status, created_by)
      VALUES ('PRJ-OC-0001', 'OC Smoke Test Project', l_cust, 'Active', 'SEED');
      DBMS_OUTPUT.PUT_LINE('  Created PRJ-OC-0001 for customer_id=' || l_cust);
    END IF;
  END IF;
END;
/

COMMIT;


PROMPT ============================================================
PROMPT Seed summary
PROMPT ============================================================

SELECT 'customer_groups' label, COUNT(*) cnt FROM oc_customer_group WHERE status = 'Active'
UNION ALL SELECT 'customers',    COUNT(*) FROM oc_customer        WHERE status = 'Active'
UNION ALL SELECT 'countries',    COUNT(*) FROM oc_country          WHERE status = 'Active'
UNION ALL SELECT 'currencies',   COUNT(*) FROM oc_currency         WHERE status = 'Active'
UNION ALL SELECT 'conv_factors', COUNT(*) FROM oc_conversion_factor WHERE status = 'Active'
UNION ALL SELECT 'items',        COUNT(*) FROM oc_catalogue_item   WHERE status = 'Active'
UNION ALL SELECT 'units',        COUNT(*) FROM oc_catalogue_unit   WHERE status = 'Active'
UNION ALL SELECT 'item_groupings', COUNT(*) FROM oc_item_grouping  WHERE status = 'Active'
UNION ALL SELECT 'projects',     COUNT(*) FROM oc_project          WHERE status = 'Active';

PROMPT >> core/07_seed.sql complete.
