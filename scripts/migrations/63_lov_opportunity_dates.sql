--==============================================================
-- migrations/63_lov_opportunity_dates.sql
-- O2C Platform — Opportunity LOV returns the opportunity's own dates
--
-- The New Estimation dialog defaults Project Start / End Date from the
-- selected OPPORTUNITY (previously from the rate card's effective dates).
-- To do that the Opportunity LOV must carry the opportunity's own
-- start / end dates.
--
-- Re-defines GET /oc/lov/opportunities to add opportunity_start_date /
-- opportunity_end_date (YYYY-MM-DD), preserving order_id + revenue_model.
-- Idempotent. Depends on: migrations/59 (opportunity dates), 51 (order_id LOV).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT GET /oc/lov/opportunities — add opportunity_start_date / opportunity_end_date
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov',
    p_pattern     => 'opportunities',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source      => q'[
SELECT
  o.opportunity_id,
  o.opportunity_code,
  o.opportunity_name,
  o.client_id,
  c.customer_name  AS client_name,
  o.status,
  o.order_id,
  TO_CHAR(o.opportunity_start_date, 'YYYY-MM-DD') AS opportunity_start_date,
  TO_CHAR(o.opportunity_end_date,   'YYYY-MM-DD') AS opportunity_end_date,
  (SELECT rc.revenue_model FROM (
     SELECT revenue_model,
            ROW_NUMBER() OVER (PARTITION BY client_id, opportunity_name
              ORDER BY CASE WHEN status = 'Approved' THEN 0 ELSE 1 END, version_no DESC) rn
       FROM oc_rate_card
      WHERE client_id = o.client_id
        AND opportunity_name = o.opportunity_name
   ) rc WHERE rc.rn = 1) AS revenue_model
FROM oc_opportunities_master o
JOIN oc_customer c ON c.customer_id = o.client_id
WHERE o.status NOT IN ('Cancelled', 'Lost')
  AND (:customer_id IS NULL OR o.client_id = :customer_id)
ORDER BY o.opportunity_name]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET oc.lov/opportunities re-defined (opportunity_start_date / opportunity_end_date).');
END;
/

PROMPT >> 63_lov_opportunity_dates.sql complete.
