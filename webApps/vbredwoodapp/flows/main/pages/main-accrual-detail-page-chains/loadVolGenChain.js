/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  function num(v) { return (v == null || v === '') ? 0 : (isNaN(Number(v)) ? 0 : Number(v)); }

  /* Resolve the rate card for this accrual the same way the estimation does:
     opportunity match first, then client + Approved. */
  function matchRateCard(allRc, clientName, oppName) {
    var clientL = (clientName || '').toLowerCase();
    var oppL    = (oppName || '').toLowerCase();
    var byOpp = oppL ? allRc.filter(function (rc) {
      return (rc.client_name || '').toLowerCase() === clientL &&
             (rc.opportunity_name || '').toLowerCase() === oppL;
    }) : [];
    if (byOpp.length) return byOpp[0];
    var byClient = allRc.filter(function (rc) {
      return rc.status === 'Approved' && (rc.client_name || '').toLowerCase() === clientL;
    });
    if (byClient.length) return byClient[0];
    return null;
  }

  /**
   * Volume Revenue Generation (accrual). Loads the volume line configs from the
   * project's rate card so the PM can enter the ACTUAL volume per line for the
   * accrual month against the baseline/original volume. The P×Q resource view is
   * overridden by this volume model (BRD §4.5).
   *
   * NOTE: exact multi-model revenue (the configured volume model) is computed
   * server-side in the estimation engine. This screen previews revenue for the
   * common rate types (flat / per-unit / slab / tier) — persistence of actuals
   * and full engine parity require a backend accrual-volume endpoint.
   */
  class loadVolGenChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var clientName = $page.variables.ad_client || '';
      var oppName    = $page.variables.ad_opp || '';

      try {
        // Resolve the rate card by client + opportunity.
        var rcId = null;
        var listResp = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/listRateCards', uriParams: {},
          parameters: { client_name: clientName }
        });
        if (listResp.ok) {
          var lb = listResp.body; if (typeof lb === 'string') { try { lb = JSON.parse(lb); } catch (e) { lb = {}; } }
          var allRc = Array.isArray(lb.items) ? lb.items : (Array.isArray(lb) ? lb : []);
          var rc = matchRateCard(allRc, clientName, oppName);
          if (rc && rc.rate_card_id) rcId = rc.rate_card_id;
        }

        var cfgLines = [];
        if (rcId) {
          var rcResp = await Actions.callRest(context, { endpoint: 'oc_ratecard/getRateCardById', uriParams: { id: rcId } });
          if (rcResp.ok) {
            var rb = rcResp.body; if (typeof rb === 'string') { try { rb = JSON.parse(rb); } catch (e) { rb = {}; } }
            cfgLines = (Array.isArray(rb.lines) ? rb.lines : []).filter(function (ln) { return ln.itemName; });
          }
        }

        // Monthly estimated volume/revenue for THIS accrual period, from the
        // estimation (oc_est_vol_monthly), keyed by rate-card volume line id.
        // This is the per-month estimate — not the contract/baseline total.
        var estByLine = {};
        var accrualId = $page.variables.ad_accrualId;
        if (accrualId != null) {
          try {
            var ORDS_BASE = $application.variables.ordsBaseUrl;
            var eResp = await fetch(ORDS_BASE + '/oc/accrual/accruals/' + accrualId + '/volume-estimate', {
              method: 'GET', credentials: 'include', headers: { 'Accept': 'application/json' }
            });
            if (eResp.ok) {
              var eb = await eResp.json();
              (eb.items || []).forEach(function (it) {
                estByLine[Number(it.rate_card_line_id)] = it;
              });
            }
          } catch (e) { estByLine = {}; }
        }

        var rows = cfgLines.map(function (ln, i) {
          var rateType = ln.rateType || 'Flat';
          var baseline = num(ln.baselineVolume);
          var lineId   = (ln.lineId != null) ? ln.lineId : (ln.lineNo != null ? ln.lineNo : (i + 1));
          var mEst     = estByLine[Number(lineId)];
          // Monthly estimated volume/revenue for the accrual period (from the
          // estimation). Fall back to the rate-card baseline only when the
          // estimation has no monthly figure for this line/period.
          var estVol   = (mEst && mEst.est_volume  != null) ? num(mEst.est_volume)  : baseline;
          var estRevM  = (mEst && mEst.est_revenue != null) ? num(mEst.est_revenue) : null;
          return {
            line_id:    lineId,
            item_name:  ln.itemName,
            unit_name:  ln.unitName || '',
            rateType:   rateType,
            rate:       num(ln.rate),
            arcUnitRate: num(ln.arcUnitRate),   // per-unit price for ARC/RRC-style items (e.g. "Per Assessment")
            rrcUnitRate: num(ln.rrcUnitRate),
            fixedAmount: num(ln.fixedAmount),
            slabs: (ln.slabs || []).map(function (s) { return { from: num(s.volumeFrom), to: (s.volumeTo == null ? null : Number(s.volumeTo)), rate: num(s.slabRate) }; }),
            tiers: (ln.tiers || []).map(function (t) { return { from: num(t.volumeFrom), to: (t.volumeTo == null ? null : Number(t.volumeTo)), unitRate: num(t.tierUnitRate), amount: num(t.tierAmount) }; }),
            // Deadband (Fixed Amount model) + Minimum Business Guarantee.
            baselineVol:   baseline,
            upsidePct:     num(ln.upsidePct),
            downsidePct:   num(ln.downsidePct),
            mbgApplicable: (String(ln.mbgApplicable || '').toLowerCase() === 'yes' || ln.mbgApplicable === true),
            mbgAmount:     num(ln.mbgAmount),
            rate_basis: rateType,
            original_vol:  baseline,        // Monthly Baseline Volume (rate card line)
            estimated_vol: estVol,          // Monthly Estimated Volume for the accrual period (from the estimation)
            actual_vol:    estVol,          // Actual Volume — PM edits this for the accrual month (defaults to the monthly estimate)
            est_rev_monthly: estRevM,       // Monthly Estimated Revenue from the estimation (null → derive from est volume)
            est_rev: 0,  est_rev_disp: '',
            computed_rev: 0, computed_rev_disp: ''
          };
        });

        // Overlay any SAVED actual volumes for this accrual (from a prior Save
        // Draft) so reopening the accrual shows the PM's entered actuals instead
        // of resetting each line back to the monthly estimate.
        if (accrualId != null) {
          try {
            var ORDS_BASE2 = $application.variables.ordsBaseUrl;
            var aResp = await fetch(ORDS_BASE2 + '/oc/accrual/accruals/' + accrualId + '/vol-actuals', {
              method: 'GET', credentials: 'include', headers: { 'Accept': 'application/json' }
            });
            if (aResp.ok) {
              var ab = await aResp.json();
              var savedByLine = {};
              (ab.items || []).forEach(function (it) { savedByLine[Number(it.rate_card_line_id)] = it; });
              rows.forEach(function (r) {
                var sv = savedByLine[Number(r.line_id)];
                if (sv && sv.actual_volume != null) { r.actual_vol = num(sv.actual_volume); }
              });
            }
          } catch (e) { /* no saved actuals yet — keep the estimate default */ }
        }

        $page.variables.volGenRows = rows;
        $page.variables.volGenRowsADP.data = rows;
        $page.variables.volGenLoaded = true;

        await Actions.callChain(context, { chain: 'volGenRecalcChain' });
      } catch (err) {
        // Even on failure, run the recalc against whatever rows we have so the
        // footer totals resolve to a formatted 0 instead of staying blank.
        $page.variables.volGenRows = $page.variables.volGenRows || [];
        $page.variables.volGenRowsADP.data = $page.variables.volGenRows;
        $page.variables.volGenLoaded = true;
        try { await Actions.callChain(context, { chain: 'volGenRecalcChain' }); }
        catch (e2) {
          $page.variables.volGenEstTotalDisplay = '';
          $page.variables.volGenTotalDisplay = '';
        }
      }
    }
  }

  return loadVolGenChain;
});
