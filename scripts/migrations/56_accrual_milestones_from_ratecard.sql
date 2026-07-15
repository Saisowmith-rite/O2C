--==============================================================
-- migrations/56_accrual_milestones_from_ratecard.sql
-- O2C Platform — Accrual milestones read live from the Rate Card
--
-- GET accruals/:id/milestones previously read oc_accrual_milestone_snap, but
-- that snapshot table is never populated (no INSERT anywhere) — so the Accrual
-- Detail "Milestones" tab was always empty. Milestones must come from the
-- project's RATE CARD (oc_rc_milestone), resolved via the accrual header's
-- rate_card_id.
--
-- Re-defines the handler to read live from oc_rc_milestone, resolving the rate
-- card the SAME way the estimation does — by client + opportunity, NOT by
-- project.rate_card_id (which is frequently null, and is what the accrual header
-- copies). Resolution order: the accrual's own rate_card_id if it has
-- milestones, else the client's rate card matching the opportunity (Approved /
-- latest version preferred).
-- Returns: milestone_id, milestone_name, due_date (target_date),
--          amount (fixed_amount), is_billed (Y when Billed/Confirmed).
-- The frontend still gates "Bill this month" by where due_date falls relative
-- to the accrual period.
--
-- Idempotent (ORDS.DEFINE_HANDLER replaces in place).
-- Depends on: accrual/07 (handler), models/milestone/01 (oc_rc_milestone),
--             oc_rate_card (client_id / opportunity_name / status / version_no).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/milestones');
  EXCEPTION WHEN OTHERS THEN NULL; END;

  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/milestones', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT m.milestone_id                          AS milestone_id,
             m.milestone_name                        AS milestone_name,
             TO_CHAR(m.target_date,'YYYY-MM-DD')     AS due_date,
             m.fixed_amount                          AS amount,
             CASE WHEN m.accrual_status IN ('Billed','Confirmed') THEN 'Y' ELSE 'N' END AS is_billed
        FROM oc_rc_milestone m
       WHERE m.rate_card_id = (
               SELECT rcid FROM (
                 SELECT rc.rate_card_id AS rcid,
                        ROW_NUMBER() OVER (
                          ORDER BY
                            CASE WHEN rc.rate_card_id = a.rate_card_id        THEN 0 ELSE 1 END,
                            CASE WHEN rc.opportunity_name = o.opportunity_name THEN 0 ELSE 1 END,
                            CASE WHEN rc.status = 'Approved'                   THEN 0 ELSE 1 END,
                            rc.version_no DESC
                        ) AS rn
                   FROM oc_accrual_header a
                   JOIN oc_project p                  ON p.project_id = a.project_id
                   LEFT JOIN oc_opportunities_master o ON o.opportunity_id = p.opportunity_id
                   JOIN oc_rate_card rc               ON rc.client_id = p.customer_id
                  WHERE a.accrual_id = :id
               ) WHERE rn = 1
             )
       ORDER BY m.target_date, m.line_no
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET accruals/:id/milestones re-defined (Rate Card via client+opportunity).');
END;
/

PROMPT >> 56_accrual_milestones_from_ratecard.sql complete.
