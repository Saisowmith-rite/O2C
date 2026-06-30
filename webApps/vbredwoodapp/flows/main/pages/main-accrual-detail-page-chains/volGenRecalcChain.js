/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  const SYM = { USD: '$', INR: '₹', GBP: '£', EUR: '€' };
  function num(v) { return (v == null || v === '') ? 0 : (isNaN(Number(v)) ? 0 : Number(v)); }

  /* Preview revenue for the common volume rate types. Exact parity with the
     configured volume model (MBG / deadband / baseline adjustments, etc.) is
     computed server-side; this covers flat / per-unit / slab / tier. */
  function computeRev(line, vol) {
    vol = num(vol);
    var rt = String(line.rateType || 'Flat').toLowerCase();

    if (rt.indexOf('flat') >= 0) {
      return num(line.fixedAmount);
    }
    if (line.slabs && line.slabs.length) {
      var rev = 0;
      line.slabs.forEach(function (s) {
        var from = num(s.from);
        var to = (s.to == null) ? Infinity : num(s.to);
        var width = Math.max(0, Math.min(vol, to) - from);
        rev += width * num(s.rate);
      });
      return rev;
    }
    if (line.tiers && line.tiers.length) {
      for (var i = 0; i < line.tiers.length; i++) {
        var t = line.tiers[i];
        var from = num(t.from);
        var to = (t.to == null) ? Infinity : num(t.to);
        if (vol >= from && vol <= to) { return num(t.amount) + num(t.unitRate) * vol; }
      }
      return 0;
    }
    // per-unit — use whichever per-unit rate the line carries (flat rate, or the
    // ARC/RRC unit rate used by "Per Assessment / Per Report"-style items).
    var perUnit = num(line.rate) || num(line.arcUnitRate) || num(line.rrcUnitRate);
    return perUnit * vol;
  }

  class volGenRecalcChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var sym = SYM[$page.variables.ad_currency] || '$';
      var rows = $page.variables.volGenRows || [];
      var total = 0, estTotal = 0;

      rows.forEach(function (r) {
        // Total Estimated Revenue (from the estimated volume) and
        // Total Actual Revenue (from the PM-entered actual volume).
        var estRev = Math.round(computeRev(r, r.estimated_vol) * 100) / 100;
        var rev    = Math.round(computeRev(r, r.actual_vol) * 100) / 100;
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
    }
  }

  return volGenRecalcChain;
});
