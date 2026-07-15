--==============================================================
-- migrations/55_masters_customer_groups_get.sql
-- O2C Platform — unlimited GET for customer groups + customers
--
-- Customer Groups and Customers were read via ORDS auto-REST (oc_customer_groups
-- / oc_customers), whose default page size is 25 (response: limit:25,
-- hasMore:true) — so only the first 25 rows loaded. This adds dedicated handlers
-- on the custom module with p_items_per_page => 0, returning ALL rows in a single
-- response (no pagination), matching the GET /oc/masters/opportunities pattern.
--
-- GET /oc/masters/customer-groups
-- GET /oc/masters/customers
--
-- Idempotent (ORDS.DEFINE_TEMPLATE/HANDLER replace in place).
-- Depends on: core/ords/03_ords_masters.sql (oc.masters module).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'customer-groups');
  EXCEPTION WHEN OTHERS THEN NULL; END;

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'customer-groups',
    p_method        => 'GET',
    p_source_type   => ORDS.source_type_collection_feed,
    p_items_per_page => 0,
    p_source        => q'[
      SELECT group_id, group_name, status, created_by, created_on, updated_by, updated_on
        FROM oc_customer_group
       ORDER BY created_on
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET /oc/masters/customer-groups defined (items_per_page 0 — no limit).');
END;
/

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'customers');
  EXCEPTION WHEN OTHERS THEN NULL; END;

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.masters',
    p_pattern       => 'customers',
    p_method        => 'GET',
    p_source_type   => ORDS.source_type_collection_feed,
    p_items_per_page => 0,
    p_source        => q'[
      SELECT customer_id, group_id, customer_name, customer_code,
             effective_date, effective_end_date, status,
             created_by, created_on, updated_by, updated_on
        FROM oc_customer
       ORDER BY created_on
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET /oc/masters/customers defined (items_per_page 0 — no limit).');
END;
/

PROMPT >> 55_masters_customer_groups_get.sql complete.
