--==============================================================
-- migrations/62_accrual_volume_estimate.sql
-- O2C Platform — monthly estimated volume/revenue for the Volume accrual
--
-- The Accrual Detail "Volume Revenue" tab showed the ESTIMATED volume/revenue
-- as the rate-card baseline (a single contract/period figure recomputed through
-- the billing engine), so the "Estimated Revenue" was a TOTAL and identical for
-- every month. It must instead be the MONTHLY estimate for the accrual period,
-- which the estimation already stores per line/month in oc_est_vol_monthly
-- (EST_VOLUME / EST_REVENUE).
--
-- Adds GET accruals/:id/volume-estimate → one row per rate-card volume line
-- with that period's estimated volume + revenue:
--   { rate_card_line_id, est_volume, est_revenue }
-- The estimation is resolved from the accrual's project the same way milestones
-- resolve the rate card (project match → opportunity match → Approved → latest),
-- then oc_est_vol_monthly is joined to oc_est_vol_line (which carries
-- rate_card_line_id) for the accrual's period_year / period_month.
--
-- Idempotent (ORDS.DEFINE_HANDLER replaces in place).
-- Depends on: accrual/07 (oc.accrual module), oc_est_vol_monthly / oc_est_vol_line,
--             oc_estimation, oc_project, oc_opportunities_master.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT -- GET accruals/:id/volume-estimate (monthly estimated volume + revenue)
BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/volume-estimate');
  EXCEPTION WHEN OTHERS THEN NULL; END;

  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/volume-estimate', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT evl.rate_card_line_id                AS rate_card_line_id,
             evm.est_volume                       AS est_volume,
             evm.est_revenue                      AS est_revenue
        FROM oc_est_vol_monthly evm
        JOIN oc_est_vol_line    evl ON evl.line_id = evm.line_id
       WHERE evl.estimation_id = (
               SELECT eid FROM (
                 SELECT e.estimation_id AS eid,
                        ROW_NUMBER() OVER (
                          ORDER BY
                            CASE WHEN e.project_id = a.project_id            THEN 0 ELSE 1 END,
                            CASE WHEN e.opportunity_name = o.opportunity_name THEN 0 ELSE 1 END,
                            CASE WHEN e.status = 'Approved'                   THEN 0 ELSE 1 END,
                            e.estimation_id DESC
                        ) AS rn
                   FROM oc_accrual_header a
                   JOIN oc_project p                  ON p.project_id = a.project_id
                   LEFT JOIN oc_opportunities_master o ON o.opportunity_id = p.opportunity_id
                   JOIN oc_estimation e               ON e.client_id = p.customer_id
                  WHERE a.accrual_id = :id
               ) WHERE rn = 1
             )
         AND evm.period_year  = (SELECT period_year  FROM oc_accrual_header WHERE accrual_id = :id)
         AND evm.period_month = (SELECT period_month FROM oc_accrual_header WHERE accrual_id = :id)
       ORDER BY evl.rate_card_line_id
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET accruals/:id/volume-estimate defined.');
END;
/

PROMPT >> 62_accrual_volume_estimate.sql complete.
