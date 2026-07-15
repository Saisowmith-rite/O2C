/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  const SYM = { USD: '$', INR: '₹', GBP: '£', EUR: '€' };
  function num(v) { return (v == null || v === '') ? 0 : (isNaN(Number(v)) ? 0 : Number(v)); }

  /* Volume billing per the sample-calculation cases:
       Flat             → Rate × Volume (constant per-unit rate)              [Case 1]
       Slab Incremental → progressive; each slab's units at that slab's rate  [Case 2]
       Slab Bulk        → entire volume at the rate of the slab it falls into [Case 3]
       Fixed Amount     → baseline Fixed Amount within the deadband; ARC added
                          above the upside deadband, RRC credited below the
                          downside deadband (tiered when tier data present)    [Case 4]
       Minimum Business Guarantee → the billed amount is floored at the MBG.
     Exact parity with the configured model is computed server-side; the ARC/RRC
     tiering here is a close preview. */

  // 'from' in the slab/tier bands is the inclusive lower bound (1-based), so the
  // exclusive lower boundary used for widths is (from - 1).
  function slabIncremental(slabs, vol) {
    var amt = 0;
    slabs.forEach(function (s) {
      var from = num(s.from), to = (s.to == null) ? Infinity : num(s.to);
      amt += Math.max(0, Math.min(vol, to) - (from - 1)) * num(s.rate);
    });
    return amt;
  }
  function slabBulk(slabs, vol) {
    var rate = 0;
    slabs.forEach(function (s) {
      var from = num(s.from), to = (s.to == null) ? Infinity : num(s.to);
      if (vol >= from && vol <= to) rate = num(s.rate);
    });
    return rate * vol;
  }
  // Progressive tier charge across the open-high interval (lo, hi] using
  // from/to/unitRate bands. Returns null when no tier covers the interval.
  function tierBands(tiers, lo, hi) {
    if (!tiers || !tiers.length || hi <= lo) return null;
    var amt = 0, covered = false;
    tiers.forEach(function (t) {
      var from = num(t.from), to = (t.to == null) ? Infinity : num(t.to), rate = num(t.unitRate);
      if (!rate) return;
      var w = Math.min(hi, to) - Math.max(lo, from - 1);
      if (w > 0) { amt += w * rate; covered = true; }
    });
    return covered ? amt : null;
  }
  function fixedDeadband(line, vol) {
    var base = num(line.fixedAmount);
    var bl   = num(line.baselineVol) || num(line.original_vol);
    if (!bl) return base;
    var upper = bl * (1 + num(line.upsidePct) / 100);
    var lower = bl * (1 - num(line.downsidePct) / 100);
    if (vol >= lower && vol <= upper) return base;                    // within deadband
    if (vol > upper) {                                                // ARC — additional charge
      var arc = tierBands(line.tiers, upper, vol);
      if (arc == null) arc = (vol - upper) * num(line.arcUnitRate);
      return base + arc;
    }
    var rrc = tierBands(line.tiers, vol, lower);                      // RRC — reduction credit
    if (rrc == null) rrc = (lower - vol) * num(line.rrcUnitRate);
    return base - rrc;
  }

  function computeRev(line, vol) {
    vol = num(vol);
    var rt = String(line.rateType || '').toLowerCase();
    var amount;

    if (rt.indexOf('slab') >= 0 && line.slabs && line.slabs.length) {
      amount = (rt.indexOf('bulk') >= 0) ? slabBulk(line.slabs, vol) : slabIncremental(line.slabs, vol);
    } else if (rt.indexOf('fixed') >= 0) {
      amount = fixedDeadband(line, vol);
    } else if (rt.indexOf('flat') >= 0) {
      amount = num(line.rate) * vol;
    } else if (line.slabs && line.slabs.length) {
      amount = slabIncremental(line.slabs, vol);
    } else {
      // per-unit fallback (flat rate, or ARC/RRC unit rate for per-assessment items)
      amount = (num(line.rate) || num(line.arcUnitRate) || num(line.rrcUnitRate)) * vol;
    }

    // Minimum Business Guarantee: the billed amount cannot fall below the MBG.
    if (line.mbgApplicable && num(line.mbgAmount) > 0 && amount < num(line.mbgAmount)) {
      amount = num(line.mbgAmount);
    }
    return amount;
  }

  class volGenRecalcChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var sym = SYM[$page.variables.ad_currency] || '$';
      var rows = $page.variables.volGenRows || [];
      var total = 0, estTotal = 0;

      // Prefer the DB engine (PKG_OC_CALC via POST /oc/accrual/volume-revenue) —
      // exact for every volume case incl. deadband ARC/RRC + MBG. The in-file
      // computeRev is a fallback for when line ids or the endpoint aren't available.
      var srv = null;
      var haveIds = rows.length > 0 && rows.every(function (r) { return r.line_id != null; });
      if (haveIds) {
        try {
          var ORDS_BASE = $application.variables.ordsBaseUrl;
          var payload = { items: rows.map(function (r) {
            return { rateCardLineId: Number(r.line_id), actualVolume: num(r.actual_vol), estimatedVolume: num(r.estimated_vol) };
          }) };
          var resp = await fetch(ORDS_BASE + '/oc/accrual/volume-revenue', {
            method: 'POST', credentials: 'include',
            headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
            body: JSON.stringify(payload)
          });
          if (resp.ok) {
            var b = await resp.json();
            srv = {};
            (b.items || []).forEach(function (it) { srv[Number(it.rateCardLineId)] = it; });
          }
        } catch (e) { srv = null; }
      }

      rows.forEach(function (r) {
        var hit = srv && srv[Number(r.line_id)];
        // MONTHLY Estimated Revenue: use the estimation's stored monthly figure
        // when present (est_rev_monthly); otherwise derive it from the monthly
        // estimated volume via the billing engine. Actual Revenue comes from the
        // PM-entered actual volume for the month.
        var estRev = (r.est_rev_monthly != null && r.est_rev_monthly !== '')
                       ? Number(r.est_rev_monthly)
                       : ((hit && hit.estimatedRevenue != null) ? Number(hit.estimatedRevenue) : computeRev(r, r.estimated_vol));
        var rev    = (hit && hit.actualRevenue    != null) ? Number(hit.actualRevenue)    : computeRev(r, r.actual_vol);
        estRev = Math.round(estRev * 100) / 100;
        rev    = Math.round(rev * 100) / 100;
        r.est_rev = estRev;
        r.est_rev_disp = sym + estRev.toLocaleString('en-US');
        r.computed_rev = rev;
        r.computed_rev_disp = sym + rev.toLocaleString('en-US');
        estTotal += estRev;
        total += rev;
      });

      // Reassign so the read-only revenue cells refresh.
      $page.variables.volGenRows = rows.slice();
      $page.variables.volGenRowsADP.data = $page.variables.volGenRows;
      $page.variables.volGenEstTotalDisplay = sym + (Math.round(estTotal * 100) / 100).toLocaleString('en-US');
      $page.variables.volGenTotalDisplay = sym + (Math.round(total * 100) / 100).toLocaleString('en-US');

      // For a Volume accrual the "Calculated Revenue" IS the volume-model actual
      // revenue (not the timesheet billable×rate). Reflect it in the header KPI so
      // it works / updates live as the PM enters actual volumes. This chain only
      // runs for Volume accruals.
      $page.variables.ad_calcRev = $page.variables.volGenTotalDisplay;
    }
  }

  return volGenRecalcChain;
});
