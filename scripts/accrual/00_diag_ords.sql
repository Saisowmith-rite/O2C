--==============================================================
-- accrual/00_diag_ords.sql
-- Read-only diagnostic for the oc.accrual ORDS 404.
--
-- RUN THIS AS THE SAME SCHEMA THE APP CALLS.
-- The app's catalog points at .../ords/o2c_uat/...  so the URL segment
-- after /ords/ is the schema's ORDS url-mapping pattern. Confirm you are
-- connected as that schema (typically O2C_UAT) before running.
--==============================================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100

PROMPT ====================================================================
PROMPT 0. Who am I / is this schema the one the app maps to?
PROMPT ====================================================================
SELECT SYS_CONTEXT('USERENV','CURRENT_USER') AS current_user,
       SYS_CONTEXT('USERENV','CON_NAME')     AS container
  FROM dual;

-- ORDS url-mapping pattern for THIS schema. The app calls /ords/o2c_uat/...,
-- so PATTERN here must be 'o2c_uat' (case-insensitive) for the endpoints to
-- resolve on this schema. If it is something else (e.g. 'cleanserite'),
-- you deployed to the wrong schema.
PROMPT -- ORDS schema mapping (expect pattern = o2c_uat):
SELECT parsing_schema, pattern, status
  FROM   user_ords_schemas;       -- if this errors, try ORDS_METADATA.ords_schemas / all_ords_schemas

PROMPT ====================================================================
PROMPT 1. Does the oc.accrual MODULE exist on this schema?
PROMPT ====================================================================
SELECT name, uri_prefix, status
  FROM   user_ords_modules
 WHERE  name = 'oc.accrual';
-- Expect 1 row: name=oc.accrual, uri_prefix=/oc/accrual/, status=PUBLISHED
-- ZERO rows  -> 07_accrual_ords.sql did not run (or ran on another schema).

PROMPT ====================================================================
PROMPT 2. Templates registered under oc.accrual (expect ~17)
PROMPT ====================================================================
SELECT t.uri_template
  FROM   user_ords_templates t
  JOIN   user_ords_modules m ON m.id = t.module_id
 WHERE  m.name = 'oc.accrual'
 ORDER  BY t.uri_template;
-- Must include 'projects' and 'calendar/:customerId/:countryId/:year/:month'.

PROMPT ====================================================================
PROMPT 3. Handlers (method per template)
PROMPT ====================================================================
SELECT t.uri_template, h.method
  FROM   user_ords_handlers h
  JOIN   user_ords_templates t ON t.id = h.template_id
  JOIN   user_ords_modules   m ON m.id = t.module_id
 WHERE  m.name = 'oc.accrual'
 ORDER  BY t.uri_template, h.method;

PROMPT ====================================================================
PROMPT 4. Did the table layer (01-06) actually deploy on this schema?
PROMPT ====================================================================
SELECT object_name, object_type, status
  FROM   user_objects
 WHERE  object_name IN ('OC_RESOURCE_ALLOCATION','OC_CLIENT_CALENDAR',
                        'OC_TIMESHEET_HEADER','OC_ACCRUAL_HEADER',
                        'V_OC_PROJECT_HEADER','V_OC_ACCRUAL_LIST',
                        'OC_OPPORTUNITIES_MASTER')
 ORDER  BY object_type, object_name;
-- Missing OC_OPPORTUNITIES_MASTER -> migrations/05 not applied -> 01 would have failed.

PROMPT ====================================================================
PROMPT Diagnosis complete.
PROMPT  - Module row missing in step 1  -> redeploy 07 on THIS schema.
PROMPT  - pattern <> o2c_uat in step 0  -> you are on the wrong schema.
PROMPT  - tables missing in step 4      -> run 01-06 first (and migrations/05).
PROMPT ====================================================================
