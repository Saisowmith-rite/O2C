--==============================================================
-- migrations/64_client_calendar_bulk_upsert.sql
-- O2C Platform — Revenue Accrual: bulk client-calendar upsert
--
-- The Client Calendar "Add Entry" dialog can apply a workday/holiday to a
-- whole date range (optionally filtered by weekday). Previously the browser
-- looped and fired ONE POST per day (20+ round-trips for a month). This adds
-- a single endpoint that upserts every day in one server round-trip.
--
--   POST oc/accrual/calendar/bulk
--     body: { customerId, countryId, opportunityId,
--             datesCsv:"YYYY-MM-DD,YYYY-MM-DD,...",
--             isWorkday:"Y"|"N", description, createdBy, updatedBy }
--     -> {"status":"ok","count":N}
--
-- The dates arrive as a comma-separated ISO list, are split in-SQL, and
-- upserted with a single MERGE (same customer+country+cal_date unique key as
-- the per-day POST calendar handler). Idempotent — re-running just redefines
-- the ORDS handler.
--
-- Idempotent. Depends on: accrual/03_client_calendar (oc_client_calendar),
--   accrual ORDS module (oc.accrual).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT POST calendar/bulk — bulk upsert calendar days (oc.accrual)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'calendar/bulk');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'calendar/bulk', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_cnt PLS_INTEGER := 0;
      BEGIN
        MERGE INTO oc_client_calendar t
        USING (
          SELECT :customerId AS cid,
                 :countryId  AS coid,
                 TO_DATE(TRIM(REGEXP_SUBSTR(:datesCsv, '[^,]+', 1, LEVEL)), 'YYYY-MM-DD') AS cdate
            FROM dual
          CONNECT BY LEVEL <= REGEXP_COUNT(:datesCsv, '[^,]+')
        ) s
        ON (t.customer_id = s.cid AND t.country_id = s.coid AND t.cal_date = s.cdate)
        WHEN MATCHED THEN UPDATE SET
          is_workday     = NVL(:isWorkday, t.is_workday),
          description    = :description,
          opportunity_id = :opportunityId,
          updated_by     = NVL(:updatedBy, NVL(:createdBy, 'SYSTEM'))
        WHEN NOT MATCHED THEN INSERT
          (customer_id, opportunity_id, country_id, cal_month, cal_year, cal_date,
           is_workday, description, created_by)
        VALUES
          (:customerId, :opportunityId, :countryId,
           EXTRACT(MONTH FROM s.cdate), EXTRACT(YEAR FROM s.cdate), s.cdate,
           NVL(:isWorkday, 'Y'), :description, NVL(:createdBy, 'SYSTEM'));
        v_cnt := SQL%ROWCOUNT;
        COMMIT; :status_code := 200;
        HTP.P('{"status":"ok","count":' || v_cnt || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
      END;
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST calendar/bulk handler defined.');
END;
/

PROMPT
PROMPT ============================================================
PROMPT migrations/64_client_calendar_bulk_upsert complete.
PROMPT ============================================================
