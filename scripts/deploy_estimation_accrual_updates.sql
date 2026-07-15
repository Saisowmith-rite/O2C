--==============================================================
-- deploy_estimation_accrual_updates.sql
-- O2C Platform — one-shot deploy for the estimation + accrual changes
-- made in this round of work. Run as the ORDS-enabled schema:
--     @deploy_estimation_accrual_updates.sql
-- (run from the scripts/ directory so the @@ relative paths resolve).
--
-- Bundles, in dependency order:
--   [1] models/estimation/08_pkg_estimation.sql  — versioning: is_latest lock on
--       guard_editable + submit_estimation; copy_estimation gains p_new_model
--       (contract-gated). CREATE OR REPLACE PACKAGE — must run before [2].
--   [2] models/estimation/09_ords.sql            — estimation ORDS handlers:
--       :id/update guards is_latest/status; :id/copy passes newModel (binds
--       :body_text once). Idempotent handler (re)definitions.
--   [3] migrations/61_accrual_confirm_honor_revenue_source.sql — Capacity accrual
--       confirm honors revenue_source (TIME vs MILESTONE). Depends on migration 46.
--   [4] migrations/62_accrual_by_project_total_hours.sql       — adds total_hours to
--       GET accruals/by-project/:projectId for the BTG "Actual till previous month".
--       Depends on migration 47.
--
-- All steps are idempotent (CREATE OR REPLACE / ORDS.DEFINE_HANDLER replace in
-- place; migrations guard their DDL), so this is safe to re-run.
--
-- Prereqs already deployed in the target: estimation model (02/08/09 base),
-- accrual module (accrual/05, 07) and migrations 46 & 47.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR CONTINUE

PROMPT ############################################################
PROMPT # O2C — Estimation + Accrual updates: deploy started
PROMPT ############################################################

PROMPT
PROMPT >>> [1/4] Estimation package (pkg_oc_estimation) ...
@@models/estimation/08_pkg_estimation.sql

PROMPT
PROMPT >>> [2/4] Estimation ORDS handlers (oc.estimation) ...
@@models/estimation/09_ords.sql

PROMPT
PROMPT >>> [3/4] Accrual confirm honors revenue_source (migration 61) ...
@@migrations/61_accrual_confirm_honor_revenue_source.sql

PROMPT
PROMPT >>> [4/4] Accruals by-project + total_hours (migration 62) ...
@@migrations/62_accrual_by_project_total_hours.sql

PROMPT
PROMPT ############################################################
PROMPT # Deploy complete. Verify pkg_oc_estimation compiled:
PROMPT #   SELECT object_name, status FROM user_objects
PROMPT #    WHERE object_name = 'PKG_OC_ESTIMATION';
PROMPT ############################################################
