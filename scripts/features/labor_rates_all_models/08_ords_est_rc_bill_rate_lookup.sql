--==============================================================
-- features/labor_rates_all_models/08_ords_est_rc_bill_rate_lookup.sql
-- O2C Platform — Estimation ORDS: RC labour line bill rate lookup
--
-- Adds GET :id/rc-bill-rate handler under oc.estimation.
--
-- Returns the bill_rate_per_hour from the rate card labour line
-- matching the given role + country for the estimation's linked
-- rate card. Used by the Add Resource dialog to pre-populate the
-- Bill Rate / HR field from the rate card instead of Corp Master.
--
-- Query params:
--   role_catalogue_id  NUMBER  — the client role to look up
--   country_id         NUMBER  — resolved to country_name via oc_country
--
-- Response:
--   {"bill_rate_per_hour": 78.125}   — when a match is found
--   {"bill_rate_per_hour": null}     — when no match (caller falls back)
--
-- Depends on: 07_ords_rc_labor_lines_sync.sql (oc_rc_labor_line populated)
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
  l_est_id      NUMBER := :id;
  l_role_id     NUMBER;
  l_country_id  NUMBER;
  l_rc_id       NUMBER;
  l_country_nm  VARCHAR2(50);
  l_bill_rate   NUMBER;
BEGIN
  -- Safely convert query params (null when omitted)
  BEGIN l_role_id    := TO_NUMBER(:role_catalogue_id); EXCEPTION WHEN OTHERS THEN l_role_id    := NULL; END;
  BEGIN l_country_id := TO_NUMBER(:country_id);        EXCEPTION WHEN OTHERS THEN l_country_id := NULL; END;

  IF l_role_id IS NULL OR l_country_id IS NULL THEN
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

  -- Resolve country_id → country_name (oc_rc_labor_line stores name, not id)
  BEGIN
    SELECT country_name INTO l_country_nm
      FROM oc_country WHERE country_id = l_country_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN l_country_nm := NULL; END;

  IF l_country_nm IS NULL THEN
    HTP.P('{"bill_rate_per_hour":null}');
    RETURN;
  END IF;

  -- Look up the labour line in the rate card
  BEGIN
    SELECT bill_rate_per_hour INTO l_bill_rate
      FROM oc_rc_labor_line
     WHERE rate_card_id      = l_rc_id
       AND role_catalogue_id = l_role_id
       AND country           = l_country_nm
       AND ROWNUM            = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN l_bill_rate := NULL; END;

  HTP.P('{"bill_rate_per_hour":' || NVL(TO_CHAR(l_bill_rate), 'null') || '}');
EXCEPTION WHEN OTHERS THEN
  HTP.P('{"bill_rate_per_hour":null,"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

PROMPT >> 08_ords_est_rc_bill_rate_lookup.sql complete.
