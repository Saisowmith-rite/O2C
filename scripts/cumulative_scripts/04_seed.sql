--==============================================================
-- cumulative_scripts/04_seed.sql
-- Seed / reference data.
-- Run AFTER 01_tables.sql AND 02_packages.sql
-- (the admin user seed calls oc_hash_password).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

-- ============================================================
-- SOURCE: core/06_auth.sql  [admin-user seed only]
-- ============================================================
INSERT INTO oc_users (email, password_hash, full_name, role, status)
  VALUES (
    'admin@rite.digital',
    oc_hash_password('admin@rite.digital', 'Admin@123'),
    'System Admin',
    'Admin',
    'Active'
  );

COMMIT;

-- ============================================================
-- SOURCE: core/07_seed.sql
-- ============================================================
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

-- ============================================================
-- SOURCE: core/08_date_format.sql  [date-format seed only]
-- ============================================================
PROMPT ============================================================
PROMPT [2/2] Seed date formats (default active: DD-MON-YYYY)
PROMPT ============================================================

DECLARE
  l_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_cnt FROM oc_date_format;
  IF l_cnt > 0 THEN
    DBMS_OUTPUT.PUT_LINE('oc_date_format already has data (' || l_cnt || ' rows) — seed skipped.');
    RETURN;
  END IF;

  INSERT INTO oc_date_format (format_key, format_label, format_display, is_active, created_by)
  VALUES ('DD-MON-YYYY', 'DD-Mon-YYYY', TO_CHAR(SYSDATE, 'DD-Mon-YYYY'), 'Y', 'SEED');
  INSERT INTO oc_date_format (format_key, format_label, format_display, is_active, created_by)
  VALUES ('DD/MM/YYYY',  'DD/MM/YYYY',  TO_CHAR(SYSDATE, 'DD/MM/YYYY'),  'N', 'SEED');
  INSERT INTO oc_date_format (format_key, format_label, format_display, is_active, created_by)
  VALUES ('MM/DD/YYYY',  'MM/DD/YYYY',  TO_CHAR(SYSDATE, 'MM/DD/YYYY'),  'N', 'SEED');
  INSERT INTO oc_date_format (format_key, format_label, format_display, is_active, created_by)
  VALUES ('YYYY-MM-DD',  'YYYY-MM-DD',  TO_CHAR(SYSDATE, 'YYYY-MM-DD'),  'N', 'SEED');
  INSERT INTO oc_date_format (format_key, format_label, format_display, is_active, created_by)
  VALUES ('DD-MM-YYYY',  'DD-MM-YYYY',  TO_CHAR(SYSDATE, 'DD-MM-YYYY'),  'N', 'SEED');

  DBMS_OUTPUT.PUT_LINE('Seeded 5 date formats (DD-MON-YYYY active).');
END;
/

COMMIT;

-- ============================================================
-- SOURCE: models/tm/02_billable_hours.sql  [billable-hours seed only]
-- ============================================================
PROMPT ============================================================
PROMPT [2/2] Seed billable hours
PROMPT ============================================================

-- Standard working hours by country and UOM.
-- Hourly = 1 by definition.
-- Daily / Weekly / Monthly vary by country labour law.
DECLARE
  PROCEDURE seed(p_country VARCHAR2, p_uom VARCHAR2, p_hours NUMBER) IS
    l_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO l_cnt
      FROM oc_billable_hours
     WHERE country = p_country AND uom = p_uom
       AND effective_from = DATE '2020-01-01';
    IF l_cnt = 0 THEN
      INSERT INTO oc_billable_hours
        (country, uom, billable_hours, effective_from, status, created_by)
      VALUES (p_country, p_uom, p_hours, DATE '2020-01-01', 'Active', 'SEED');
    END IF;
  END;
BEGIN
  -- India (8h day, 5-day week, 21.67 days/month, 260 days/year)
  seed('India','Hourly',       1);
  seed('India','Daily',        8);
  seed('India','Weekly',      40);
  seed('India','Fortnightly', 80);
  seed('India','Monthly',    173.33);
  seed('India','Yearly',    2080);

  -- USA (8h day, 5-day week, 2080h/year)
  seed('United States','Hourly',       1);
  seed('United States','Daily',        8);
  seed('United States','Weekly',      40);
  seed('United States','Fortnightly', 80);
  seed('United States','Monthly',    173.33);
  seed('United States','Yearly',    2080);

  -- UK (7.5h day, 37.5h week)
  seed('United Kingdom','Hourly',       1);
  seed('United Kingdom','Daily',        7.5);
  seed('United Kingdom','Weekly',      37.5);
  seed('United Kingdom','Fortnightly', 75);
  seed('United Kingdom','Monthly',    162.5);
  seed('United Kingdom','Yearly',    1950);

  -- Germany (8h day, 40h week, 220 working days/year)
  seed('Germany','Hourly',       1);
  seed('Germany','Daily',        8);
  seed('Germany','Weekly',      40);
  seed('Germany','Fortnightly', 80);
  seed('Germany','Monthly',    173.33);
  seed('Germany','Yearly',    1760);

  -- Australia (7.6h day, 38h week)
  seed('Australia','Hourly',       1);
  seed('Australia','Daily',        7.6);
  seed('Australia','Weekly',      38);
  seed('Australia','Fortnightly', 76);
  seed('Australia','Monthly',    164.67);
  seed('Australia','Yearly',    1976);
END;
/

COMMIT;

PROMPT >> models/tm/02_billable_hours.sql complete.

-- ============================================================
-- SOURCE: models/estimation/01_master_tables.sql  [oc_est_cost_type LOV seed only]
-- ============================================================
-- Seed: Other Cost - Labor
BEGIN
  INSERT INTO oc_est_cost_type (category, type_name, status, created_by, created_on)
  SELECT 'Other Cost - Labor', 'Shift Allowance', 'Active', 'SEED', SYSTIMESTAMP
  FROM DUAL
  WHERE NOT EXISTS (
    SELECT 1 FROM oc_est_cost_type
    WHERE category = 'Other Cost - Labor' AND type_name = 'Shift Allowance'
  );
  COMMIT;
END;
/

-- Seed: Other Cost Non-Labor
DECLARE
  TYPE t_names IS TABLE OF VARCHAR2(100);
  l_names t_names := t_names(
    'Software - Trade', 'Third Party Tools', 'Hardware Purchases',
    'Communication', 'Services - Passthrough', 'Cost of Capital', 'Others - Opex'
  );
BEGIN
  FOR i IN 1 .. l_names.COUNT LOOP
    INSERT INTO oc_est_cost_type (category, type_name, status, created_by, created_on)
    SELECT 'Other Cost Non-Labor', l_names(i), 'Active', 'SEED', SYSTIMESTAMP
    FROM DUAL
    WHERE NOT EXISTS (
      SELECT 1 FROM oc_est_cost_type
      WHERE category = 'Other Cost Non-Labor' AND type_name = l_names(i)
    );
  END LOOP;
  COMMIT;
END;
/

-- Seed: Other Revenue
DECLARE
  TYPE t_names IS TABLE OF VARCHAR2(100);
  l_names t_names := t_names(
    'Software - Trade', 'Third Party Tools', 'Hardware Purchases',
    'Communication', 'Services - Passthrough', 'Cost of Capital', 'Others - Opex',
    'Shift Allowance', 'Transition Revenue'
  );
BEGIN
  FOR i IN 1 .. l_names.COUNT LOOP
    INSERT INTO oc_est_cost_type (category, type_name, status, created_by, created_on)
    SELECT 'Other Revenue', l_names(i), 'Active', 'SEED', SYSTIMESTAMP
    FROM DUAL
    WHERE NOT EXISTS (
      SELECT 1 FROM oc_est_cost_type
      WHERE category = 'Other Revenue' AND type_name = l_names(i)
    );
  END LOOP;
  COMMIT;
END;
/

-- ============================================================
-- SOURCE: migrations/26_item_grouping.sql  [oc_item_grouping seed only]
-- ============================================================
MERGE INTO oc_item_grouping ig
USING (SELECT 'AMS'           grouping_name, 'Application Management Services' descr FROM dual UNION ALL
       SELECT 'IMS',          'Infrastructure Management Services'                  FROM dual UNION ALL
       SELECT 'BPOS',         'Business Process Outsourcing Services'               FROM dual UNION ALL
       SELECT 'Manufacturing','Manufacturing'                                       FROM dual) s
ON (UPPER(ig.grouping_name) = UPPER(s.grouping_name))
WHEN NOT MATCHED THEN
  INSERT (grouping_name, description, status, created_by)
  VALUES (s.grouping_name, s.descr, 'Active', 'SEED');

COMMIT;

-- ============================================================
-- SOURCE: migrations/29_seed_item_unit_links.sql
-- ============================================================
PROMPT -- Link standard items -> standard units (only where item.unit_id is NULL)
UPDATE oc_catalogue_item i
   SET i.unit_id = (
        SELECT u.unit_id
          FROM oc_catalogue_unit u
         WHERE u.unit_name = CASE i.item_name
                               WHEN 'Emails'                 THEN 'Per Email'
                               WHEN 'Voice Calls'            THEN 'Per Minute'
                               WHEN 'Transactions Processed' THEN 'Per Transaction'
                               WHEN 'Invoices Processed'     THEN 'Per Invoice'
                               WHEN 'Tickets Resolved'       THEN 'Per Ticket'
                             END)
 WHERE i.unit_id IS NULL
   AND i.item_name IN ('Emails','Voice Calls','Transactions Processed','Invoices Processed','Tickets Resolved')
   AND EXISTS (SELECT 1 FROM oc_catalogue_unit u2
                WHERE u2.unit_name = CASE i.item_name
                               WHEN 'Emails'                 THEN 'Per Email'
                               WHEN 'Voice Calls'            THEN 'Per Minute'
                               WHEN 'Transactions Processed' THEN 'Per Transaction'
                               WHEN 'Invoices Processed'     THEN 'Per Invoice'
                               WHEN 'Tickets Resolved'       THEN 'Per Ticket'
                             END
                  AND u2.unit_id NOT IN (SELECT unit_id FROM oc_catalogue_item WHERE unit_id IS NOT NULL));

COMMIT;

PROMPT >> migrations/29_seed_item_unit_links.sql complete.

-- ============================================================
-- SOURCE: migrations/30_vol_line_locations.sql  [seed DML only]
-- ============================================================
-- NOTE: migrations/30_vol_line_locations.sql contains only the CREATE TABLE /
--       index for OC_RC_VOL_LINE_LOCATION (+ an ORDS re-apply reminder PROMPT).
--       It has NO seed DML, so nothing is included here. The table DDL belongs
--       in the tables script, not this seed script.

--==============================================================
-- EXCLUDED — one-time legacy data migrations (no-ops on a fresh DB):
--   * models/tm/05_restructure_additional_info.sql
--       (legacy JSON migration)
--   * models/capacity/01_merge_milestone_tables.sql
--       (migrates + drops oc_rc_capacity_milestone)
--   * migrations/11_fix_pnl_formulas.sql
--   * migrations/12_fix_tm_labor_revenue.sql
--   * migrations/21-24 backfills
--       (decision: base P&L package — no recompute / backfill needed for a
--        fresh install)
--==============================================================

-- ============================================================
-- SOURCE: migrations/38_country_location_map.sql  [seed DML only]
-- (appended 2026-06-27 — session sync)
-- Flag the Offshore countries here by country_code. Everything else
-- resolves to Onsite automatically via V_OC_COUNTRY_LOCATION.
-- ============================================================
MERGE INTO oc_country_location_map m
USING (
  SELECT ct.country_id, 'Offshore' AS location_type
    FROM oc_country ct
   WHERE ct.country_code IN ('IND')
) s
ON (m.country_id = s.country_id)
WHEN MATCHED THEN
  UPDATE SET m.location_type = s.location_type,
             m.status        = 'Active',
             m.updated_by    = 'SEED'
WHEN NOT MATCHED THEN
  INSERT (country_id, location_type, status, created_by)
  VALUES (s.country_id, s.location_type, 'Active', 'SEED');
COMMIT;
