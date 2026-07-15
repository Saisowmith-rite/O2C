--==============================================================
-- features/labor_rates_all_models/14_ords_rc_estimation_revenue_lookup.sql
-- O2C Platform — Rate Card ORDS: linked Estimation revenue/date lookup
--
-- Adds GET :id/estimation-revenue handler under oc.ratecard.
--
-- Spec 4.8 "Billing Milestones" reqs 2-4 need the Rate Card's Milestone
-- page to show the linked Estimation's Gross Revenue (for the live delta
-- vs. the RC's milestone total) and the Estimation's date range (to
-- validate milestone Target Dates fall inside it). This endpoint returns
-- both in one lookup so the RC page doesn't need two round trips.
--
-- Response:
--   {"linked":false}                                            -- no estimation points at this RC yet
--   {"linked":true,"estimationId":123,"estimationNumber":"EST-2026-100037",
--    "grossRevenue":45000,"startDate":"2026-01-01","endDate":"2026-12-31"}
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard',
    p_pattern => ':id/estimation-revenue');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard',
    p_pattern       => ':id/estimation-revenue', p_method => 'GET',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => '',
    p_source => q'~
DECLARE
  l_rc_id      NUMBER := :id;
  l_est_id     NUMBER;
  l_est_no     VARCHAR2(50);
  l_start_dt   DATE;
  l_end_dt     DATE;
  l_gross_rev  NUMBER;
BEGIN
  BEGIN
    SELECT estimation_id, estimation_number, start_date, end_date
      INTO l_est_id, l_est_no, l_start_dt, l_end_dt
      FROM oc_estimation
     WHERE rate_card_id = l_rc_id
       AND ROWNUM = 1
     ORDER BY estimation_id DESC;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    HTP.P('{"linked":false}');
    RETURN;
  END;

  SELECT NVL(SUM(gross_revenue), 0) INTO l_gross_rev
    FROM oc_est_pnl_monthly
   WHERE estimation_id = l_est_id;

  HTP.P('{"linked":true,"estimationId":' || l_est_id ||
        ',"estimationNumber":"' || REPLACE(l_est_no, '"', '\"') || '"' ||
        ',"grossRevenue":' || l_gross_rev ||
        ',"startDate":"' || TO_CHAR(l_start_dt, 'YYYY-MM-DD') || '"' ||
        ',"endDate":"' || TO_CHAR(l_end_dt, 'YYYY-MM-DD') || '"}');
EXCEPTION WHEN OTHERS THEN
  HTP.P('{"linked":false,"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

PROMPT >> 14_ords_rc_estimation_revenue_lookup.sql complete.
