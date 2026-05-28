--==============================================================
-- 31_add_customer_code.sql
-- Adds CUSTOMER_CODE (short-name reference, e.g. 'EY') to
-- OC_CUSTOMER. Nullable; globally unique (case-insensitive).
-- Acts as the traceable reference for external data feeds,
-- mirroring the role of COUNTRY_CODE in OC_COUNTRY.
--
-- Safe to re-run: column/index existence checked before adding.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] ADD CUSTOMER_CODE column to OC_CUSTOMER
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_customer ADD (CUSTOMER_CODE VARCHAR2(20 CHAR))';
  DBMS_OUTPUT.PUT_LINE('OK: oc_customer.customer_code added.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('oc_customer.customer_code already exists (OK).');
  ELSE RAISE;
  END IF;
END;
/

PROMPT ============================================================
PROMPT [2/2] CREATE unique index on UPPER(CUSTOMER_CODE)
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'CREATE UNIQUE INDEX uk_oc_cust_code_ci
    ON oc_customer (UPPER(customer_code))';
  DBMS_OUTPUT.PUT_LINE('OK: uk_oc_cust_code_ci created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('uk_oc_cust_code_ci already exists (OK).');
  ELSE RAISE;
  END IF;
END;
/

PROMPT ============================================================
PROMPT DONE. Verify:
PROMPT   SELECT customer_id, customer_name, customer_code
PROMPT     FROM oc_customer ORDER BY 1;
PROMPT ============================================================
