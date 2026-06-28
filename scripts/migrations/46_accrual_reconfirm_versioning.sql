--==============================================================
-- migrations/46_accrual_reconfirm_versioning.sql
-- O2C Platform — Reconfirm + version history for Revenue Accrual
--
-- Adds the ability to re-open a Confirmed accrual ("Reconfirm" -> status
-- 'Pending Confirmation') and keeps a version-history audit of every Confirm /
-- Reopen action.
--
-- [1] Extend oc_accrual_header.status to allow 'Pending Confirmation'.
-- [2] Create oc_accrual_version (one row per Confirm/Reopen snapshot).
-- [3] Re-define POST accruals/:id/confirm — accept Draft OR Pending Confirmation,
--     and write a 'Confirmed' version row.
-- [4] New POST accruals/:id/reconfirm — Confirmed -> Pending Confirmation, write
--     a 'Reopened' version row.
-- [5] New GET  accruals/:id/versions — version history feed (newest first).
--
-- Idempotent. Depends on: accrual/05 (oc_accrual_header/line), accrual/07.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/5] Allow status 'Pending Confirmation' on oc_accrual_header
PROMPT ============================================================
DECLARE
  e_no_constraint EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_no_constraint, -2443);
BEGIN
  BEGIN
    EXECUTE IMMEDIATE 'ALTER TABLE oc_accrual_header DROP CONSTRAINT chk_oc_acr_status';
  EXCEPTION WHEN e_no_constraint THEN NULL; END;
  EXECUTE IMMEDIATE
    'ALTER TABLE oc_accrual_header ADD CONSTRAINT chk_oc_acr_status ' ||
    'CHECK (status IN (''Draft'',''Confirmed'',''Pending Confirmation''))';
  DBMS_OUTPUT.PUT_LINE('chk_oc_acr_status now allows Pending Confirmation.');
END;
/

PROMPT ============================================================
PROMPT [2/5] Create oc_accrual_version (version history)
PROMPT ============================================================
DECLARE
  v_exists NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_exists FROM user_tables WHERE table_name = 'OC_ACCRUAL_VERSION';
  IF v_exists = 0 THEN
    EXECUTE IMMEDIATE q'[
      CREATE TABLE oc_accrual_version (
        VERSION_ID              NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
        ACCRUAL_ID              NUMBER             NOT NULL,
        VERSION_NO              NUMBER             NOT NULL,
        ACTION                  VARCHAR2(30 CHAR)  NOT NULL,
        STATUS                  VARCHAR2(30 CHAR),
        TOTAL_CALC_REVENUE      NUMBER(18,2),
        TOTAL_MILESTONE_REVENUE NUMBER(18,2),
        TOTAL_RESOURCES         NUMBER,
        ACTION_BY               VARCHAR2(100 CHAR),
        ACTION_ON               TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
        CONSTRAINT uk_oc_acrv_ver UNIQUE (accrual_id, version_no),
        CONSTRAINT fk_oc_acrv_acr FOREIGN KEY (accrual_id)
          REFERENCES oc_accrual_header(accrual_id) ON DELETE CASCADE
      )
    ]';
    DBMS_OUTPUT.PUT_LINE('oc_accrual_version created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('oc_accrual_version already exists — skipped.');
  END IF;
END;
/

PROMPT ============================================================
PROMPT [3/5] Re-define POST accruals/:id/confirm — version-aware
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/confirm', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE
        v_total NUMBER(18,2);
        v_mil   NUMBER(18,2);
        v_res   NUMBER;
        v_ver   NUMBER;
        v_by    VARCHAR2(100) := NVL(:confirmedBy,'SYSTEM');
      BEGIN
        UPDATE oc_accrual_line
           SET calculated_revenue =
                 COALESCE(volume_revenue, pq_revenue,
                          NVL(billable_hours,0) * NVL(bill_rate_per_hr,0))
         WHERE accrual_id = :id;
        SELECT NVL(SUM(calculated_revenue),0) INTO v_total
          FROM oc_accrual_line WHERE accrual_id = :id;
        UPDATE oc_accrual_header
           SET total_calc_revenue = v_total,
               status       = 'Confirmed',
               confirmed_by = v_by,
               confirmed_on = SYSTIMESTAMP,
               updated_by   = v_by
         WHERE accrual_id = :id AND status IN ('Draft','Pending Confirmation');
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Accrual not found or already confirmed"}');
          RETURN;
        END IF;

        SELECT total_milestone_revenue, total_resources INTO v_mil, v_res
          FROM oc_accrual_header WHERE accrual_id = :id;
        SELECT NVL(MAX(version_no),0)+1 INTO v_ver
          FROM oc_accrual_version WHERE accrual_id = :id;
        INSERT INTO oc_accrual_version
          (accrual_id, version_no, action, status, total_calc_revenue,
           total_milestone_revenue, total_resources, action_by)
        VALUES
          (:id, v_ver, 'Confirmed', 'Confirmed', v_total, v_mil, v_res, v_by);

        COMMIT; :status_code := 200;
        HTP.P('{"accrualId":' || :id || ',"version":' || v_ver ||
              ',"totalCalcRevenue":' || v_total || ',"status":"Confirmed"}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST accruals/:id/confirm re-defined (version-aware).');
END;
/

PROMPT ============================================================
PROMPT [4/5] POST accruals/:id/reconfirm — Confirmed -> Pending Confirmation
PROMPT ============================================================
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/reconfirm'); EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/reconfirm', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE
        v_total NUMBER(18,2);
        v_mil   NUMBER(18,2);
        v_res   NUMBER;
        v_ver   NUMBER;
        v_by    VARCHAR2(100) := NVL(:reopenedBy,'SYSTEM');
      BEGIN
        UPDATE oc_accrual_header
           SET status     = 'Pending Confirmation',
               updated_by = v_by,
               updated_on = SYSTIMESTAMP
         WHERE accrual_id = :id AND status = 'Confirmed';
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Only a Confirmed accrual can be reconfirmed"}');
          RETURN;
        END IF;

        SELECT total_calc_revenue, total_milestone_revenue, total_resources
          INTO v_total, v_mil, v_res
          FROM oc_accrual_header WHERE accrual_id = :id;
        SELECT NVL(MAX(version_no),0)+1 INTO v_ver
          FROM oc_accrual_version WHERE accrual_id = :id;
        INSERT INTO oc_accrual_version
          (accrual_id, version_no, action, status, total_calc_revenue,
           total_milestone_revenue, total_resources, action_by)
        VALUES
          (:id, v_ver, 'Reopened', 'Pending Confirmation', v_total, v_mil, v_res, v_by);

        COMMIT; :status_code := 200;
        HTP.P('{"accrualId":' || :id || ',"version":' || v_ver ||
              ',"status":"Pending Confirmation"}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST accruals/:id/reconfirm defined.');
END;
/

PROMPT ============================================================
PROMPT [5/5] GET accruals/:id/versions — version history feed
PROMPT ============================================================
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/versions'); EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/versions', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT version_id, accrual_id, version_no, action, status,
             total_calc_revenue, total_milestone_revenue, total_resources,
             action_by,
             TO_CHAR(action_on,'YYYY-MM-DD"T"HH24:MI:SS') AS action_on
        FROM oc_accrual_version
       WHERE accrual_id = :id
       ORDER BY version_no DESC
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET accruals/:id/versions defined.');
END;
/

PROMPT
PROMPT ============================================================
PROMPT migrations/46_accrual_reconfirm_versioning complete.
PROMPT ============================================================
