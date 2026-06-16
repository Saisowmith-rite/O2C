--==============================================================
-- core/00_drop_all.sql
-- O2C Platform — Full Schema Wipe (preserves auth tables)
--
-- Drops all O2C business tables, sequences, and triggers in
-- dependency order (children first). Auth tables
-- (oc_users, oc_sessions, oc_invites) are preserved.
--
-- WARNING: All business data is permanently deleted. Dev/test only.
--
-- Usage: Run this before install_all.sql for a clean reinstall.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT  O2C Platform — Dropping business objects (auth preserved)
PROMPT ============================================================

-- ============================================================
-- T&M Model (deepest leaf tables first)
-- ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_rc_tm_discount  CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_rc_tm_cola      CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_rc_tm_info      CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_rc_uom_billable CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_rc_labor_line   CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_role_catalogue  CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_billable_hours  CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- ============================================================
-- Milestone / Capacity Model
-- ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_rc_milestone    CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- ============================================================
-- Volume Model
-- ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_rc_vol_tier     CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_rc_vol_slab     CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_rc_vol_line     CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- ============================================================
-- Revenue / Calculation Tables
-- ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_revenue_calc_approval CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_revenue_calc_line     CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_revenue_calc          CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_project               CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- ============================================================
-- Rate Card Header
-- ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_rate_card_history  CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_rate_card_approval CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_rate_card          CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- ============================================================
-- Master Tables
-- ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_currency           CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_customer           CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_customer_group     CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_country            CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_conversion_factor  CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_catalogue_item     CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_catalogue_unit     CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- ============================================================
-- Sequences
-- ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP SEQUENCE seq_oc_rate_card_num'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP SEQUENCE seq_oc_calc_num'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- ============================================================
-- Triggers (dropped with tables, but belt-and-suspenders)
-- ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP TRIGGER trg_oc_rc_number'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TRIGGER trg_oc_calc_number'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

PROMPT
PROMPT >> Business objects dropped. Auth tables preserved.
PROMPT >> Run install_all.sql to reinstall.
PROMPT ============================================================
