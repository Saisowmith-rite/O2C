--==============================================================
-- migrations/14b_fix_vol_monthly_get.sql
-- O2C Platform — Fix GET :id/vol-monthly handler
--
-- 14_vol_restore_pnl.sql: POST :id/compute-pnl succeeded.
-- GET :id/vol-monthly failed — source_type_collection_feed with
-- a JOIN causes ORDS to raise a null exception at definition time
-- in some Oracle versions. Re-defining as source_type_plsql with
-- an explicit template and HTP.P output is always reliable.
--
-- Run as the ORDS-enabled schema in SQL Developer.
-- Idempotent: replaces the handler if it partially exists.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT Patching GET :id/vol-monthly (plsql source)
PROMPT ============================================================

BEGIN
  -- Explicit template first — idempotent (ignore "already exists")
  BEGIN
    ORDS.DEFINE_TEMPLATE(
      p_module_name => 'oc.estimation',
      p_pattern     => ':id/vol-monthly');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Template already exists: ' || SQLERRM);
  END;

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/vol-monthly',
    p_method        => 'GET',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => '',
    p_source => q'~
DECLARE
  l_clob CLOB    := '{"items":[';
  l_sep  CHAR(1) := '';
BEGIN
  FOR rec IN (
    SELECT vl.rate_card_line_id,
           m.line_id,
           m.period_year,
           m.period_month,
           m.est_volume
      FROM oc_est_vol_monthly m
      JOIN oc_est_vol_line    vl ON vl.line_id = m.line_id
     WHERE vl.estimation_id = :id
       AND vl.is_active     = 'Y'
     ORDER BY m.line_id, m.period_year, m.period_month
  ) LOOP
    l_clob := l_clob || l_sep
      || '{"rate_card_line_id":' || rec.rate_card_line_id
      || ',"line_id":'           || rec.line_id
      || ',"period_year":'       || rec.period_year
      || ',"period_month":'      || rec.period_month
      || ',"est_volume":'        || NVL(TO_CHAR(rec.est_volume), 'null')
      || '}';
    l_sep := ',';
  END LOOP;
  l_clob := l_clob || ']}';
  :status_code := 200;
  HTP.P(l_clob);
EXCEPTION WHEN OTHERS THEN
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET :id/vol-monthly defined (plsql source). OK.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('FAILED: ' || SQLERRM);
END;
/

PROMPT
PROMPT ============================================================
PROMPT  14b complete.
PROMPT  GET :id/vol-monthly now uses source_type_plsql.
PROMPT  Response format: {"items":[{rate_card_line_id, line_id,
PROMPT                               period_year, period_month,
PROMPT                               est_volume}, ...]}
PROMPT  (loadVolumeChain.js already parses this format)
PROMPT ============================================================
