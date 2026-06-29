-- ============================================================
-- 55_seed_opportunities_master.sql
-- Seed OC_OPPORTUNITIES_MASTER from "Project Master Sync.xlsx"
-- (distinct Client + Opportunity per sheet).
--
-- Scope: 88 opportunities across 22 clients that exist in OC_CUSTOMER.
-- 18 clients in the workbook are NOT yet in the customer master and are
-- EXCLUDED (see list at bottom). Add those customers first, then extend
-- this script, to seed their opportunities.
--
-- NOTE: The original schema had CONSTRAINT uq_opp_name UNIQUE(opportunity_name)
-- (global). The workbook reuses opportunity names across clients
-- (e.g. "Advisory Delivery Support" for Sterling + Crestwood), so Step 1
-- replaces it with UNIQUE(client_id, opportunity_name) -- per-client
-- uniqueness, matching the app's own client_id+opportunity_name LOV dedup.
-- Re-runnable: each INSERT is guarded by NOT EXISTS on (client_id, name).
-- ============================================================
SET DEFINE OFF
PROMPT
PROMPT === 55_seed_opportunities_master.sql ===

-- ------------------------------------------------------------
-- Step 1: swap global unique(name) -> unique(client_id, name)
-- ------------------------------------------------------------
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_opportunities_master DROP CONSTRAINT uq_opp_name';
  DBMS_OUTPUT.PUT_LINE('Dropped uq_opp_name.');
EXCEPTION WHEN OTHERS THEN
  -- ORA-02443: constraint does not exist (already dropped) -> ignore
  DBMS_OUTPUT.PUT_LINE('uq_opp_name drop skipped: ' || SQLERRM);
END;
/
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_opportunities_master ADD CONSTRAINT uq_opp_client_name UNIQUE (client_id, opportunity_name)';
  DBMS_OUTPUT.PUT_LINE('Added uq_opp_client_name.');
EXCEPTION WHEN OTHERS THEN
  -- ORA-02261: such unique/PK already exists; ORA-00955: name in use -> ignore
  DBMS_OUTPUT.PUT_LINE('uq_opp_client_name add skipped: ' || SQLERRM);
END;
/

-- ------------------------------------------------------------
-- Step 2: seed opportunities (idempotent)
-- ------------------------------------------------------------

  -- Sterling Advisory Group (CLIENT_ID 6)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Advisory Delivery Support', 6, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Advisory Delivery Support' AND client_id=6);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Advisory Support Pod', 6, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Advisory Support Pod' AND client_id=6);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Compliance Assessment Services', 6, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Compliance Assessment Services' AND client_id=6);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Operating Model Transformation', 6, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Operating Model Transformation' AND client_id=6);

  -- Lexford Legal LLP (CLIENT_ID 7)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Contract Lifecycle Automation', 7, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Contract Lifecycle Automation' AND client_id=7);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Document Review Volume', 7, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Document Review Volume' AND client_id=7);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Legal Advisory Services', 7, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Legal Advisory Services' AND client_id=7);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Legal Operations Pod', 7, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Legal Operations Pod' AND client_id=7);

  -- Apex Industrial Systems (CLIENT_ID 8)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'MES Implementation Program', 8, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='MES Implementation Program' AND client_id=8);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'MES Run & Support Pod', 8, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='MES Run & Support Pod' AND client_id=8);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Plant Systems Maintenance', 8, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Plant Systems Maintenance' AND client_id=8);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Unit Inspection Services', 8, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Unit Inspection Services' AND client_id=8);

  -- Northwind Motors (CLIENT_ID 9)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Automation Maintenance Pod', 9, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Automation Maintenance Pod' AND client_id=9);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Digital Twin & Analytics Rollout', 9, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Digital Twin & Analytics Rollout' AND client_id=9);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Manufacturing Solution Advisory', 9, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Manufacturing Solution Advisory' AND client_id=9);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Preventive Maintenance Volume', 9, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Preventive Maintenance Volume' AND client_id=9);

  -- Horizon Customer Solutions (CLIENT_ID 12)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'CX Transformation Program', 12, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='CX Transformation Program' AND client_id=12);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Contact Center Capacity Pod', 12, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Contact Center Capacity Pod' AND client_id=12);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Customer Interaction Volume', 12, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Customer Interaction Volume' AND client_id=12);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Operations Support Desk', 12, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Operations Support Desk' AND client_id=12);

  -- Vertex Process Outsourcing (CLIENT_ID 13)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'F&A Delivery Capacity Pod', 13, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='F&A Delivery Capacity Pod' AND client_id=13);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'F&A Transition & Automation', 13, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='F&A Transition & Automation' AND client_id=13);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Invoice Processing Volume', 13, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Invoice Processing Volume' AND client_id=13);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Process Excellence Advisory', 13, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Process Excellence Advisory' AND client_id=13);

  -- Meridian Trust Bank (CLIENT_ID 18)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Branch Banking Run & Maintain', 18, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Branch Banking Run & Maintain' AND client_id=18);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Core Banking Modernization', 18, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Core Banking Modernization' AND client_id=18);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Digital Onboarding Platform Build', 18, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Digital Onboarding Platform Build' AND client_id=18);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Payments Transaction Processing BPO', 18, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Payments Transaction Processing BPO' AND client_id=18);

  -- Cascade Capital Partners (CLIENT_ID 19)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Investor KYC & Onboarding Volume', 19, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Investor KYC & Onboarding Volume' AND client_id=19);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Portfolio Analytics Implementation', 19, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Portfolio Analytics Implementation' AND client_id=19);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Wealth Operations Capacity Pod', 19, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Wealth Operations Capacity Pod' AND client_id=19);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Wealth Platform Rollout', 19, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Wealth Platform Rollout' AND client_id=19);

  -- Caregiver Health Systems (CLIENT_ID 20)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'EHR Application Maintenance', 20, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='EHR Application Maintenance' AND client_id=20);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'EHR Modernization Program', 20, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='EHR Modernization Program' AND client_id=20);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'EHR Run & Support Pod', 20, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='EHR Run & Support Pod' AND client_id=20);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Medical Coding Services', 20, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Medical Coding Services' AND client_id=20);

  -- Vitalis Health Plans (CLIENT_ID 21)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Claims Operations Pod', 21, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Claims Operations Pod' AND client_id=21);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Claims Platform Implementation', 21, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Claims Platform Implementation' AND client_id=21);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Claims Processing Volume', 21, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Claims Processing Volume' AND client_id=21);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Healthcare Solution Advisory', 21, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Healthcare Solution Advisory' AND client_id=21);

  -- Nimbus Contact Group (CLIENT_ID 23)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'CX Transformation Program', 23, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='CX Transformation Program' AND client_id=23);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Contact Center Pod', 23, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Contact Center Pod' AND client_id=23);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Customer Interaction Volume', 23, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Customer Interaction Volume' AND client_id=23);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Operations Support Desk', 23, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Operations Support Desk' AND client_id=23);

  -- Ledger Financial Services (CLIENT_ID 24)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'F&A Delivery Pod', 24, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='F&A Delivery Pod' AND client_id=24);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'F&A Transition & Automation', 24, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='F&A Transition & Automation' AND client_id=24);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Invoice Processing Volume', 24, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Invoice Processing Volume' AND client_id=24);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Operations Management', 24, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Operations Management' AND client_id=24);

  -- TalentBridge HRO (CLIENT_ID 25)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'HR Operations Pod', 25, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='HR Operations Pod' AND client_id=25);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'HR Operations Transition', 25, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='HR Operations Transition' AND client_id=25);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Process Excellence Advisory', 25, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Process Excellence Advisory' AND client_id=25);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Transaction Processing Volume', 25, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Transaction Processing Volume' AND client_id=25);

  -- Crestwood Audit & Tax (CLIENT_ID 26)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Advisory Delivery Support', 26, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Advisory Delivery Support' AND client_id=26);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Advisory Support Pod', 26, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Advisory Support Pod' AND client_id=26);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Compliance Assessment Services', 26, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Compliance Assessment Services' AND client_id=26);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Operating Model Transformation', 26, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Operating Model Transformation' AND client_id=26);

  -- Beacon Engineering Consultants (CLIENT_ID 27)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Document Review Volume', 27, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Document Review Volume' AND client_id=27);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Engagement Delivery', 27, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Engagement Delivery' AND client_id=27);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Engineering Advisory Pod', 27, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Engineering Advisory Pod' AND client_id=27);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Engineering Advisory Program', 27, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Engineering Advisory Program' AND client_id=27);

  -- Halcyon HR Advisory (CLIENT_ID 28)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Advisory Report Services', 28, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Advisory Report Services' AND client_id=28);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'HR Advisory Pod', 28, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='HR Advisory Pod' AND client_id=28);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'HR Transformation Program', 28, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='HR Transformation Program' AND client_id=28);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Practice Advisory', 28, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Practice Advisory' AND client_id=28);

  -- Forge Metals Corporation (CLIENT_ID 31)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'MES Implementation Program', 31, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='MES Implementation Program' AND client_id=31);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'MES Support Pod', 31, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='MES Support Pod' AND client_id=31);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Plant Systems Support', 31, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Plant Systems Support' AND client_id=31);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Unit Inspection Services', 31, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Unit Inspection Services' AND client_id=31);

  -- Vantage Aerospace (CLIENT_ID 32)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Automation Engineering', 32, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Automation Engineering' AND client_id=32);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Automation Maintenance Pod', 32, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Automation Maintenance Pod' AND client_id=32);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Digital Twin Rollout', 32, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Digital Twin Rollout' AND client_id=32);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Preventive Maintenance Volume', 32, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Preventive Maintenance Volume' AND client_id=32);

  -- GreenLeaf Consumer Goods (CLIENT_ID 33)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Manufacturing Advisory', 33, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Manufacturing Advisory' AND client_id=33);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Quality Systems Pod', 33, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Quality Systems Pod' AND client_id=33);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Smart Factory Program', 33, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Smart Factory Program' AND client_id=33);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Work Order Services', 33, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Work Order Services' AND client_id=33);

  -- Summit Medical Group (CLIENT_ID 34)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'EHR Application Support', 34, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='EHR Application Support' AND client_id=34);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'EHR Platform Implementation', 34, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='EHR Platform Implementation' AND client_id=34);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'EHR Support Pod', 34, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='EHR Support Pod' AND client_id=34);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Medical Coding Services', 34, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Medical Coding Services' AND client_id=34);

  -- BlueRidge Health Network (CLIENT_ID 35)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Care Management Platform Build', 35, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Care Management Platform Build' AND client_id=35);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Claims Processing Services', 35, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Claims Processing Services' AND client_id=35);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Clinical Ops Pod', 35, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Clinical Ops Pod' AND client_id=35);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Interoperability Engineering', 35, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Interoperability Engineering' AND client_id=35);

  -- PureLife Pharmacy Services (CLIENT_ID 40)
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Clinical Solution Advisory', 40, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Clinical Solution Advisory' AND client_id=40);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Encounter Processing Services', 40, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Encounter Processing Services' AND client_id=40);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Pharmacy Systems Modernization', 40, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Pharmacy Systems Modernization' AND client_id=40);
  INSERT INTO oc_opportunities_master (opportunity_name, client_id, status, created_by, created_on)
  SELECT 'Pharmacy Systems Pod', 40, 'Open', 'SEED', SYSTIMESTAMP FROM dual
  WHERE NOT EXISTS (SELECT 1 FROM oc_opportunities_master WHERE opportunity_name='Pharmacy Systems Pod' AND client_id=40);
COMMIT;
PROMPT
PROMPT Seeded opportunities for 22 mapped clients.

-- ============================================================
-- EXCLUDED clients (present in workbook, NOT in OC_CUSTOMER):
--   Aldgate Insurance Group
--   Atlas Customer Care
--   BrightSpark Electronics
--   Cardinal Strategy Partners
--   Cedarbrook Children's Hospital
--   Coastal Diagnostics Labs
--   Equinox Capital Markets
--   Harborline Credit Union
--   HarvestPro Foods
--   Ironclad Legal Group
--   Keystone National Bank
--   Meadowview Senior Care
--   Pinnacle Asset Management
--   Quantum Back Office
--   SafeGuard Mutual Insurance
--   Sterling Payroll Services
--   Summit Tax & Assurance
--   Titan Heavy Equipment
-- ============================================================
SET DEFINE ON
