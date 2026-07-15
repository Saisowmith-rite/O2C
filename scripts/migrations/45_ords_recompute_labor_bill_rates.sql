--==============================================================
-- migrations/45_ords_recompute_labor_bill_rates.sql
-- O2C Platform — Rate Card ORDS: Recompute stored bill_rate_per_hour
--
-- POST /oc/ratecards/:id/recompute-labor-rates
--
-- Called by saveAndReturnChain (UOM Billable Hours page) after
-- oc_rc_uom_billable is updated, so that oc_rc_labor_line.bill_rate_per_hour
-- reflects the new billable_hours before sync-rls-bill-rates runs.
--
-- Without this, changing UOM billable hours leaves bill_rate_per_hour stale
-- (last value computed during updateRateCard) and sync-rls-bill-rates would
-- push the old rate to all linked RLS lines.
--
-- Recompute logic mirrors updateRateCard:
--   1. oc_rc_uom_billable (rate-card-specific override)
--   2. oc_billable_hours MAX(effective_from) (global fallback)
--
-- Only rows with uom_bill_rate > 0 are touched.
-- Safe to re-run: DEFINE_HANDLER replaces existing handler.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.ratecard',
    p_pattern     => ':id/recompute-labor-rates');

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard',
    p_pattern       => ':id/recompute-labor-rates',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body   CLOB          := :body_text;
  l_user   VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'), 'system');
  l_rc_id  NUMBER        := :id;
  l_rows   NUMBER        := 0;
  l_bh     NUMBER;
  l_bph    NUMBER;
BEGIN
  -- Verify rate card exists
  BEGIN
    SELECT 1 INTO l_rows FROM oc_rate_card WHERE rate_card_id = l_rc_id;
    l_rows := 0;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    :status_code := 404;
    HTP.P('{"error":"Rate card not found"}');
    RETURN;
  END;

  FOR lbl IN (
    SELECT line_id, country, uom, uom_bill_rate
      FROM oc_rc_labor_line
     WHERE rate_card_id  = l_rc_id
       AND uom_bill_rate > 0
  ) LOOP
    l_bh  := NULL;
    l_bph := NULL;

    -- Step 1: rate-card-specific billable hours override
    BEGIN
      SELECT billable_hours INTO l_bh
        FROM oc_rc_uom_billable
       WHERE rate_card_id   = l_rc_id
         AND LOWER(country) = LOWER(lbl.country)
         AND ROWNUM         = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN l_bh := NULL; END;

    -- Step 2: global fallback — most-recent active row for this country+uom
    IF l_bh IS NULL THEN
      BEGIN
        SELECT billable_hours INTO l_bh
          FROM oc_billable_hours
         WHERE LOWER(country)    = LOWER(lbl.country)
           AND LOWER(uom)        = LOWER(lbl.uom)
           AND status            = 'Active'
           AND effective_from    = (
                 SELECT MAX(effective_from)
                   FROM oc_billable_hours
                  WHERE LOWER(country) = LOWER(lbl.country)
                    AND LOWER(uom)     = LOWER(lbl.uom)
                    AND status         = 'Active');
      EXCEPTION WHEN NO_DATA_FOUND THEN l_bh := NULL; END;
    END IF;

    IF NVL(l_bh, 0) > 0 THEN
      l_bph := ROUND(lbl.uom_bill_rate / l_bh, 4);
    END IF;

    IF l_bph IS NOT NULL THEN
      UPDATE oc_rc_labor_line
         SET bill_rate_per_hour = l_bph,
             updated_by         = l_user,
             updated_on         = SYSTIMESTAMP
       WHERE line_id = lbl.line_id;
      l_rows := l_rows + SQL%ROWCOUNT;
    END IF;
  END LOOP;

  COMMIT;
  HTP.P('{"recomputed":' || l_rows || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

PROMPT >> 45_ords_recompute_labor_bill_rates.sql complete.
