SET DEFINE OFF
SET SERVEROUTPUT ON
--==============================================================
-- install_cumulative.sql
-- O2C Platform — Cumulative Master Installer
--
-- Runs the consolidated per-type scripts in dependency order.
-- Execute in SQL Developer / SQLcl as the ORDS-enabled schema.
--
-- Run order matters:
--   00 (optional drop) -> 01 tables -> 02 packages -> 03 views
--   -> 04 seed -> 05 ords
--
-- 06_seed_test_demo.sql is OPTIONAL (non-production demo data) and
-- is intentionally NOT run here. Run it manually if you want the
-- volume-billing test scenarios.
--
-- Usage:  @install_cumulative.sql
--==============================================================

PROMPT ============================================================
PROMPT  O2C Platform — Cumulative Install (Started)
PROMPT ============================================================

-- Uncomment the next line for a destructive clean rebuild:
-- @@00_drop_all.sql

PROMPT
PROMPT [1/5] Tables, sequences, triggers, indexes, constraints...
@@01_tables.sql

PROMPT
PROMPT [2/5] Functions and PL/SQL packages...
@@02_packages.sql

PROMPT
PROMPT [3/5] Views...
@@03_views.sql

PROMPT
PROMPT [4/5] Seed / reference data...
@@04_seed.sql

PROMPT
PROMPT [5/5] ORDS modules and handlers...
@@05_ords.sql

PROMPT
PROMPT ============================================================
PROMPT  O2C Platform — Cumulative Install Complete
PROMPT ============================================================
