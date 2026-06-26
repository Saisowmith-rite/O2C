--==============================================================
-- features/labor_rates_all_models/08_ords_est_rc_bill_rate_lookup.sql
-- O2C Platform — Estimation ORDS: RC labour line bill rate lookup
--
-- Adds GET :id/rc-bill-rate handler under oc.estimation.
--
-- Computes bill_rate_per_hour on-the-fly (uom_bill_rate / billable_hours)
-- using the same two-step billable hours lookup as the rate card UI:
--   1. oc_rc_uom_billable (rate-card-specific override)
--   2. oc_billable_hours with MAX(effective_from) (global fallback)
-- This always matches what the Labour Rates tab displays, regardless
-- of what is stored in oc_rc_labor_line.bill_rate_per_hour.
--
-- Query params:
--   corp_role_id  NUMBER  — oc_corp_role_master.role_id (from the RLS dialog dropdown)
--   country_id    NUMBER  — resolved to country_name via oc_country
--
-- The corp role name is used to match oc_rc_labor_line.role_name, since
-- the RLS dropdown uses oc_corp_role_master IDs which differ from
-- oc_rc_labor_line.role_catalogue_id (oc_role_catalogue IDs).
--
-- Response:
--   {"bill_rate_per_hour": 87.5}   — when a match is found
--   {"bill_rate_per_hour": null}   — when no match (caller falls back)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/rc-bill-rate');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/rc-bill-rate', p_method => 'GET',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => '',
    p_source => q'~
DECLARE
  l_est_id        NUMBER := :id;
  l_corp_role_id  NUMBER;
  l_country_id    NUMBER;
  l_rc_id         NUMBER;
  l_role_nm       VARCHAR2(200);
  l_country_nm    VARCHAR2(50);
  l_uom_bill_rate NUMBER;
  l_uom           VARCHAR2(30);
  l_bh            NUMBER;
  l_bill_rate     NUMBER;
BEGIN
  -- Safely convert query params (null when omitted)
  -- corp_role_id may arrive as either :corp_role_id or legacy :role_catalogue_id
  BEGIN l_corp_role_id := TO_NUMBER(NVL(:corp_role_id, :role_catalogue_id)); EXCEPTION WHEN OTHERS THEN l_corp_role_id := NULL; END;
  BEGIN l_country_id   := TO_NUMBER(:country_id);                            EXCEPTION WHEN OTHERS THEN l_country_id   := NULL; END;

  IF l_corp_role_id IS NULL OR l_country_id IS NULL THEN
    HTP.P('{"bill_rate_per_hour":null}');
    RETURN;
  END IF;

  -- Get rate card linked to this estimation
  BEGIN
    SELECT rate_card_id INTO l_rc_id
      FROM oc_estimation WHERE estimation_id = l_est_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    HTP.P('{"bill_rate_per_hour":null}');
    RETURN;
  END;

  IF l_rc_id IS NULL THEN
    HTP.P('{"bill_rate_per_hour":null}');
    RETURN;
  END IF;

  -- Resolve corp_role_id → role_name (oc_rc_labor_line stores role_name, not corp role_id)
  BEGIN
    SELECT role_name INTO l_role_nm
      FROM oc_corp_role_master WHERE role_id = l_corp_role_id AND ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN l_role_nm := NULL; END;

  IF l_role_nm IS NULL THEN
    HTP.P('{"bill_rate_per_hour":null}');
    RETURN;
  END IF;

  -- Resolve country_id → country_name (oc_rc_labor_line stores name, not id)
  BEGIN
    SELECT country_name INTO l_country_nm
      FROM oc_country WHERE country_id = l_country_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN l_country_nm := NULL; END;

  IF l_country_nm IS NULL THEN
    HTP.P('{"bill_rate_per_hour":null}');
    RETURN;
  END IF;

  -- Get uom_bill_rate and uom from the labour line matching by role_name + country
  BEGIN
    SELECT uom_bill_rate, uom
      INTO l_uom_bill_rate, l_uom
      FROM oc_rc_labor_line
     WHERE rate_card_id      = l_rc_id
       AND UPPER(role_name)  = UPPER(l_role_nm)
       AND UPPER(country)    = UPPER(l_country_nm)
       AND ROWNUM            = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    HTP.P('{"bill_rate_per_hour":null}');
    RETURN;
  END;

  IF NVL(l_uom_bill_rate, 0) = 0 THEN
    HTP.P('{"bill_rate_per_hour":null}');
    RETURN;
  END IF;

  -- Step 1: rate-card-specific billable hours override
  BEGIN
    SELECT billable_hours INTO l_bh
      FROM oc_rc_uom_billable
     WHERE rate_card_id   = l_rc_id
       AND LOWER(country) = LOWER(l_country_nm)
       AND ROWNUM         = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN l_bh := NULL; END;

  -- Step 2: global fallback — most-recent active row for this country+uom
  IF l_bh IS NULL THEN
    BEGIN
      SELECT billable_hours INTO l_bh
        FROM oc_billable_hours
       WHERE LOWER(country) = LOWER(l_country_nm)
         AND LOWER(uom)     = LOWER(l_uom)
         AND status         = 'Active'
         AND effective_from = (
               SELECT MAX(effective_from)
                 FROM oc_billable_hours
                WHERE LOWER(country) = LOWER(l_country_nm)
                  AND LOWER(uom)     = LOWER(l_uom)
                  AND status         = 'Active'
             );
    EXCEPTION WHEN NO_DATA_FOUND THEN l_bh := NULL; END;
  END IF;

  IF NVL(l_bh, 0) > 0 THEN
    l_bill_rate := ROUND(l_uom_bill_rate / l_bh, 4);
  END IF;

  HTP.P('{"bill_rate_per_hour":' || NVL(TO_CHAR(l_bill_rate), 'null') || '}');
EXCEPTION WHEN OTHERS THEN
  HTP.P('{"bill_rate_per_hour":null,"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

PROMPT >> 08_ords_est_rc_bill_rate_lookup.sql complete.
