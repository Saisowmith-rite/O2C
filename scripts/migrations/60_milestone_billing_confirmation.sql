--==============================================================
-- migrations/60_milestone_billing_confirmation.sql
-- O2C Platform — persist Milestone billing confirmation on the Accrual
--
-- The Accrual Detail "Milestones" tab lets the PM tick "Bill This Month" and
-- set a confirmation date for milestones DUE in the accrual period, but until
-- now that was UI-only — nothing was saved, so the state was lost on reload and
-- never fed the milestone revenue roll-up.
--
-- Milestones live on the Rate Card (oc_rc_milestone) and are billed once, so
-- the confirmation is stored there:
--   [1] ALTER oc_rc_milestone ADD (BILLED_ON DATE, BILLED_BY VARCHAR2(100)).
--       accrual_status already carries the billed flag ('Billed' vs 'Pending').
--   [2] GET accruals/:id/milestones — re-defined (superset of migration 56) to
--       also return billed_on / billed_by so the confirm date/flag persist.
--   [3] POST accruals/:id/milestones/confirm — batch upsert of the current
--       period's confirmations: {confirmedBy, items:[{milestoneId, bill,
--       confirmDate}]}. Updates are SCOPED to the accrual's resolved rate card
--       (same client+opportunity resolution as migration 56) so one accrual
--       cannot flip another project's milestones.
--
-- Idempotent (column adds guarded; ORDS.DEFINE_HANDLER replaces in place).
-- Depends on: migrations/56 (GET handler + resolution), models/milestone/01
--   (oc_rc_milestone), oc.accrual ORDS module.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT -- [1] oc_rc_milestone billing-confirmation columns
DECLARE
  PROCEDURE add_col(p_ddl VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_ddl;
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = -1430 THEN NULL;  -- column already exists
    ELSE RAISE; END IF;
  END;
BEGIN
  add_col('ALTER TABLE oc_rc_milestone ADD (billed_on DATE)');
  add_col('ALTER TABLE oc_rc_milestone ADD (billed_by VARCHAR2(100))');
  DBMS_OUTPUT.PUT_LINE('oc_rc_milestone billing columns ensured.');
END;
/

PROMPT -- [2] GET accruals/:id/milestones (superset of migration 56, + billed_on/by)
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
             CASE WHEN m.accrual_status IN ('Billed','Confirmed') THEN 'Y' ELSE 'N' END AS is_billed,
             TO_CHAR(m.billed_on,'YYYY-MM-DD')       AS billed_on,
             m.billed_by                             AS billed_by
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
  DBMS_OUTPUT.PUT_LINE('GET accruals/:id/milestones re-defined (+ billed_on/billed_by).');
END;
/

PROMPT -- [3] POST accruals/:id/milestones/confirm (batch upsert)
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/milestones/confirm');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.accrual', p_pattern => 'accruals/:id/milestones/confirm', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body  CLOB := :body_text;
  l_actor VARCHAR2(100) := NVL(JSON_VALUE(l_body, '$.confirmedBy'), 'VBCS_USER');
  l_rcid  NUMBER;
  l_cnt   PLS_INTEGER := 0;
BEGIN
  -- Resolve the accrual's rate card exactly as the milestones GET does, so we
  -- only ever touch milestones that belong to THIS accrual's rate card.
  SELECT rcid INTO l_rcid FROM (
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
  ) WHERE rn = 1;

  FOR r IN (
    SELECT milestone_id, bill, confirm_date
      FROM JSON_TABLE(l_body, '$.items[*]' COLUMNS (
             milestone_id NUMBER        PATH '$.milestoneId',
             bill         VARCHAR2(1)   PATH '$.bill',
             confirm_date VARCHAR2(10)  PATH '$.confirmDate'))
  ) LOOP
    UPDATE oc_rc_milestone
       SET accrual_status = CASE WHEN r.bill = 'Y' THEN 'Billed' ELSE 'Pending' END,
           billed_on      = CASE WHEN r.bill = 'Y'
                                 THEN NVL(TO_DATE(r.confirm_date,'YYYY-MM-DD'), TRUNC(SYSDATE))
                                 ELSE NULL END,
           billed_by      = CASE WHEN r.bill = 'Y' THEN l_actor ELSE NULL END,
           updated_by     = l_actor,
           updated_on     = SYSTIMESTAMP
     WHERE milestone_id = r.milestone_id
       AND rate_card_id = l_rcid;
    l_cnt := l_cnt + SQL%ROWCOUNT;
  END LOOP;

  COMMIT;
  :status_code := 200;
  HTP.P('{"updated":' || l_cnt || '}');
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    :status_code := 404;
    HTP.P('{"error":"No rate card resolved for this accrual."}');
  WHEN OTHERS THEN
    ROLLBACK;
    :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST accruals/:id/milestones/confirm defined.');
END;
/

PROMPT >> 60_milestone_billing_confirmation.sql complete.
