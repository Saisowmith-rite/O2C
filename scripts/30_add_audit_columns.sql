--==============================================================
-- 30_add_audit_columns.sql
-- Adds missing audit columns to child tables:
--
--   OC_RATE_CARD_LINE    -> created_by, created_on, updated_by, updated_on
--   OC_RATE_CARD_SLAB    -> created_by, created_on, updated_by, updated_on
--   OC_RATE_CARD_TIER    -> created_by, created_on, updated_by, updated_on
--   OC_REVENUE_CALC_LINE -> created_by, created_on, updated_by, updated_on
--
-- Existing rows are backfilled from their parent record.
-- Depends on: 02, 03, 12, 13, 20
-- Safe to re-run: NO (ALTER TABLE will fail if columns exist)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/4] Add audit columns to OC_RATE_CARD_LINE
PROMPT ============================================================

ALTER TABLE oc_rate_card_line ADD (
  created_by  VARCHAR2(100) DEFAULT 'MIGRATION' NOT NULL,
  created_on  TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  updated_by  VARCHAR2(100),
  updated_on  TIMESTAMP
);

-- Backfill from parent rate card
UPDATE oc_rate_card_line rcl
   SET created_by = (SELECT created_by FROM oc_rate_card WHERE rate_card_id = rcl.rate_card_id),
       created_on = (SELECT created_on FROM oc_rate_card WHERE rate_card_id = rcl.rate_card_id)
 WHERE created_by = 'MIGRATION';

COMMIT;
DBMS_OUTPUT.PUT_LINE('OC_RATE_CARD_LINE audit columns added and backfilled.');


PROMPT ============================================================
PROMPT [2/4] Add audit columns to OC_RATE_CARD_SLAB
PROMPT ============================================================

ALTER TABLE oc_rate_card_slab ADD (
  created_by  VARCHAR2(100) DEFAULT 'MIGRATION' NOT NULL,
  created_on  TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  updated_by  VARCHAR2(100),
  updated_on  TIMESTAMP
);

-- Backfill from parent rate card via line
UPDATE oc_rate_card_slab s
   SET created_by = (SELECT rc.created_by FROM oc_rate_card_line rcl
                       JOIN oc_rate_card rc ON rc.rate_card_id = rcl.rate_card_id
                      WHERE rcl.line_id = s.line_id),
       created_on = (SELECT rc.created_on FROM oc_rate_card_line rcl
                       JOIN oc_rate_card rc ON rc.rate_card_id = rcl.rate_card_id
                      WHERE rcl.line_id = s.line_id)
 WHERE created_by = 'MIGRATION';

COMMIT;
DBMS_OUTPUT.PUT_LINE('OC_RATE_CARD_SLAB audit columns added and backfilled.');


PROMPT ============================================================
PROMPT [3/4] Add audit columns to OC_RATE_CARD_TIER
PROMPT ============================================================

ALTER TABLE oc_rate_card_tier ADD (
  created_by  VARCHAR2(100) DEFAULT 'MIGRATION' NOT NULL,
  created_on  TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  updated_by  VARCHAR2(100),
  updated_on  TIMESTAMP
);

-- Backfill from parent rate card via line
UPDATE oc_rate_card_tier t
   SET created_by = (SELECT rc.created_by FROM oc_rate_card_line rcl
                       JOIN oc_rate_card rc ON rc.rate_card_id = rcl.rate_card_id
                      WHERE rcl.line_id = t.line_id),
       created_on = (SELECT rc.created_on FROM oc_rate_card_line rcl
                       JOIN oc_rate_card rc ON rc.rate_card_id = rcl.rate_card_id
                      WHERE rcl.line_id = t.line_id)
 WHERE created_by = 'MIGRATION';

COMMIT;
DBMS_OUTPUT.PUT_LINE('OC_RATE_CARD_TIER audit columns added and backfilled.');


PROMPT ============================================================
PROMPT [4/4] Add audit columns to OC_REVENUE_CALC_LINE
PROMPT ============================================================

ALTER TABLE oc_revenue_calc_line ADD (
  created_by  VARCHAR2(100) DEFAULT 'MIGRATION' NOT NULL,
  created_on  TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  updated_by  VARCHAR2(100),
  updated_on  TIMESTAMP
);

-- Backfill from parent revenue calc
UPDATE oc_revenue_calc_line ln
   SET created_by = (SELECT created_by FROM oc_revenue_calc WHERE calc_id = ln.calc_id),
       created_on = (SELECT created_on FROM oc_revenue_calc WHERE calc_id = ln.calc_id)
 WHERE created_by = 'MIGRATION';

COMMIT;
DBMS_OUTPUT.PUT_LINE('OC_REVENUE_CALC_LINE audit columns added and backfilled.');

PROMPT >> 30_add_audit_columns.sql complete.
PROMPT >> Next: re-run 12_deploy_ratecard_module.sql, 20_oc_ratecard_update.sql,
PROMPT >>        and 13_deploy_revenuecalc_module.sql to deploy updated handlers.
