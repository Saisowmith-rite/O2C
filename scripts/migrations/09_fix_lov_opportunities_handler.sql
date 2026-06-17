--==============================================================
-- migrations/09_fix_lov_opportunities_handler.sql
-- O2C Platform — Fix oc.lov / opportunities GET handler
--
-- 05b_remediate_lov_module.sql selected client_name directly
-- from oc_opportunities_master, which has no such column.
-- ORDS compiles the collection_feed SELECT into a PL/SQL block;
-- the ORA-00904 (invalid identifier) is wrapped as 403 Forbidden.
--
-- Fix: JOIN oc_customer to retrieve customer_name AS client_name.
--
-- Idempotent.  Run as the ORDS-enabled schema in SQL Developer.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT Fix GET oc.lov / opportunities  (add JOIN oc_customer)
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov',
    p_pattern     => 'opportunities',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source      => q'[
      SELECT o.opportunity_id,
             o.opportunity_name,
             o.client_id,
             c.customer_name AS client_name,
             o.status
        FROM oc_opportunities_master o
        JOIN oc_customer c ON c.customer_id = o.client_id
       WHERE o.status NOT IN ('Cancelled', 'Lost')
       ORDER BY UPPER(o.opportunity_name)
    ]'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET oc.lov/opportunities fixed (client_name JOIN added).');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Fix error: ' || SQLERRM);
END;
/

PROMPT
PROMPT ============================================================
PROMPT  Migration 09 complete.
PROMPT  GET /oc/lov/opportunities now JOINs oc_customer for client_name
PROMPT ============================================================
