--==============================================================
-- migrations/48_lov_opportunity_revenue_model.sql
-- O2C Platform — Opportunity LOV returns the rate card's revenue model
--
-- On the New/Edit Project dialog, selecting an Opportunity should auto-populate
-- the Revenue Model. The model is the one on that opportunity's rate card,
-- resolved by CLIENT + OPPORTUNITY (best version: Approved, then highest
-- version_no) — the same client+opportunity chain used elsewhere.
--
-- Re-defines GET /oc/lov/opportunities to add revenue_model.
-- Idempotent. Depends on: migrations/32 (oc.lov/opportunities), core (oc_rate_card).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT GET /oc/lov/opportunities — add revenue_model (from rate card)
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.lov',
    p_pattern        => 'opportunities',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_source         => q'[
SELECT
  o.opportunity_id,
  o.opportunity_code,
  o.opportunity_name,
  o.client_id,
  c.customer_name  AS client_name,
  o.status,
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
  DBMS_OUTPUT.PUT_LINE('GET oc.lov/opportunities re-defined (revenue_model).');
END;
/

PROMPT
PROMPT ============================================================
PROMPT migrations/48_lov_opportunity_revenue_model complete.
PROMPT ============================================================
