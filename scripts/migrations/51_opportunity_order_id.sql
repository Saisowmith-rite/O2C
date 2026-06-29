--==============================================================
-- migrations/51_opportunity_order_id.sql
-- O2C Platform — Order ID generated on the Opportunity master
--
-- Order ID format:  <CUSTOMER_CODE><DDMMYYYY><NNN>
--   - CUSTOMER_CODE : oc_customer.customer_code of the opportunity's client
--   - DDMMYYYY       : date the Order ID is generated (today)
--   - NNN            : 3-digit sequence, reset PER CUSTOMER PER DAY
--
-- The Order ID is tagged to the opportunity (oc_opportunities_master.ORDER_ID)
-- the first time it is needed (on first project creation) and reused thereafter.
--
-- Adds:
--   1. ORDER_ID column on oc_opportunities_master.
--   2. POST /oc/masters/opportunities/:opportunity_id/order-id  (generate + tag, idempotent)
--   3. Re-defines GET /oc/lov/opportunities to also return order_id.
--
-- Idempotent. Depends on: migrations/20 (oc.masters opportunities), 48 (lov).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT -- Step 1: add ORDER_ID column (ignore if it already exists)
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_opportunities_master ADD (order_id VARCHAR2(60))';
  DBMS_OUTPUT.PUT_LINE('oc_opportunities_master.ORDER_ID added.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN DBMS_OUTPUT.PUT_LINE('ORDER_ID already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT -- Step 2: POST /oc/masters/opportunities/:opportunity_id/order-id
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters',
    p_pattern => 'opportunities/:opportunity_id/order-id');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'opportunities/:opportunity_id/order-id',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => '',
    p_source        => q'~
DECLARE
  l_opp_id NUMBER := :opportunity_id;
  l_order  VARCHAR2(60);
  l_code   VARCHAR2(20);
  l_date   VARCHAR2(8) := TO_CHAR(SYSDATE, 'DDMMYYYY');
  l_prefix VARCHAR2(40);
  l_seq    NUMBER;
BEGIN
  -- Already tagged? return the existing Order ID (idempotent).
  SELECT order_id INTO l_order
    FROM oc_opportunities_master WHERE opportunity_id = l_opp_id;
  IF l_order IS NOT NULL THEN
    HTP.P('{"order_id":"' || l_order || '","generated":false}');
    RETURN;
  END IF;

  -- Customer code of the opportunity's client.
  SELECT c.customer_code INTO l_code
    FROM oc_opportunities_master o
    JOIN oc_customer c ON c.customer_id = o.client_id
   WHERE o.opportunity_id = l_opp_id;

  l_prefix := l_code || l_date;

  -- Per customer, per day: count Order IDs already issued with this prefix.
  SELECT COUNT(*) + 1 INTO l_seq
    FROM oc_opportunities_master
   WHERE order_id LIKE l_prefix || '%';

  l_order := l_prefix || LPAD(l_seq, 3, '0');

  UPDATE oc_opportunities_master
     SET order_id = l_order
   WHERE opportunity_id = l_opp_id;
  COMMIT;

  HTP.P('{"order_id":"' || l_order || '","generated":true}');
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    :status_code := 404;
    HTP.P('{"error":"Opportunity not found"}');
  WHEN OTHERS THEN
    ROLLBACK;
    :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST oc.masters/opportunities/:id/order-id defined.');
END;
/

PROMPT -- Step 3: re-define GET /oc/lov/opportunities to include order_id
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
  DBMS_OUTPUT.PUT_LINE('GET oc.lov/opportunities re-defined (order_id).');
END;
/

PROMPT >> 51_opportunity_order_id.sql complete.
