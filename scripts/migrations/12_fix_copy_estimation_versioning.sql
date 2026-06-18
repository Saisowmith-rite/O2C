--==============================================================
-- migrations/12_fix_copy_estimation_versioning.sql
-- O2C Platform — Copy = new VERSION under the SAME estimation number
--
-- Problem:
--   "Copy Estimation" created a brand-new ESTIMATION_NUMBER
--   (e.g. EST-2026-100005 copied to EST-2026-100036). Business-wise a
--   copy is just a new VERSION of the same estimation, so the number
--   must stay constant — only VERSION_NO advances (V0.001 -> V0.002).
--
-- Root cause:
--   pkg_oc_estimation.copy_estimation inserts the new header WITHOUT an
--   estimation_number, so trigger trg_oc_est_number always minted a fresh
--   one. copy_estimation already sets PARENT_ESTIMATION_ID on the new row,
--   so the trigger can tell a version-copy from a brand-new estimation.
--
-- Fix (2 parts):
--   1. trg_oc_est_number — when PARENT_ESTIMATION_ID is set, inherit the
--      parent's ESTIMATION_NUMBER; otherwise mint a fresh one (unchanged).
--   2. GET /oc/estimations/list — default to the latest version only
--      (is_latest = 'Y') so a number is not listed twice after a copy.
--      An explicit ?is_latest=N still returns superseded versions.
--
-- Idempotent. Run as the ORDS-enabled schema in SQL Developer.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] trg_oc_est_number — inherit parent number on version copy
PROMPT ============================================================

CREATE OR REPLACE TRIGGER trg_oc_est_number
BEFORE INSERT ON oc_estimation
FOR EACH ROW
BEGIN
  IF :NEW.estimation_number IS NULL THEN
    -- Versioned copy: reuse the parent's business number (same estimation,
    -- new version). Only a brand-new estimation gets a freshly minted number.
    IF :NEW.parent_estimation_id IS NOT NULL THEN
      BEGIN
        SELECT estimation_number
          INTO :NEW.estimation_number
          FROM oc_estimation
         WHERE estimation_id = :NEW.parent_estimation_id;
      EXCEPTION WHEN NO_DATA_FOUND THEN
        :NEW.estimation_number := NULL;
      END;
    END IF;

    IF :NEW.estimation_number IS NULL THEN
      :NEW.estimation_number :=
        'EST-' || TO_CHAR(SYSDATE, 'YYYY') || '-' || seq_oc_estimation_num.NEXTVAL;
    END IF;
  END IF;
END;
/

PROMPT ============================================================
PROMPT [2/2] GET oc.estimation / list — default to latest version only
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => 'list', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT e.estimation_id,
             e.estimation_number,
             e.estimation_name,
             c.customer_name                         AS client_name,
             e.opportunity_name,
             e.model                                 AS revenue_model,
             e.contract_number,
             e.project_id,
             e.currency_code,
             e.status,
             e.version_no,
             e.is_latest,
             TO_CHAR(e.start_date, 'YYYY-MM-DD')     AS start_date,
             TO_CHAR(e.end_date,   'YYYY-MM-DD')     AS end_date,
             e.created_by,
             TO_CHAR(e.created_on, 'YYYY-MM-DD')     AS created_on,
             NVL(p.total_net_rev, 0)                 AS total_net_revenue,
             NVL(p.total_oper_margin, 0)             AS total_operating_margin
        FROM oc_estimation e
        JOIN oc_customer   c ON e.client_id = c.customer_id
        LEFT JOIN (
          SELECT estimation_id,
                 SUM(net_revenue)       AS total_net_rev,
                 SUM(operating_margin)  AS total_oper_margin
            FROM oc_est_pnl_monthly
           GROUP BY estimation_id
        ) p ON p.estimation_id = e.estimation_id
       WHERE (:status IS NULL OR e.status = :status)
         AND (:model  IS NULL OR e.model  = :model)
         AND (:client_name IS NULL OR UPPER(c.customer_name) LIKE '%' || UPPER(:client_name) || '%')
         AND e.is_latest = NVL(:is_latest, 'Y')
       ORDER BY e.created_on DESC
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Fixed: list defaults to is_latest=Y; trigger inherits parent number.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/

PROMPT
PROMPT ============================================================
PROMPT  Migration 12 complete.
PROMPT  - Copy now keeps the same ESTIMATION_NUMBER (new VERSION_NO)
PROMPT  - List shows only the latest version per estimation number
PROMPT ============================================================
