/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  function covers(startDate, endDate, s, e) {
    // A rate row "covers" the allocation window when it starts on/before the
    // allocation start and ends on/after the allocation end. Missing rate dates
    // are treated as open-ended.
    if (s && startDate && startDate > s) return false;
    if (e && endDate   && endDate   < e) return false;
    return true;
  }

  class raResolveRatesChain extends ActionChain {

    /* Auto-populates the Add-Resource rates for the selected Client Role:
     *   - Bill Rate/hr  <- rate card labour line (role + country + date window)
     *   - Corp Cost/hr  <- Corporate Rate Master (role + country [+ grade] + date window)
     * Both fields are read-only in the dialog; this is their sole source. */
    async run(context) {
      const { $page } = context;
      var rec     = $page.variables.newResourceRecord || {};
      var role    = rec.client_role;
      if (!role) { return; }

      var country = rec.country;
      var grade   = rec.grade;
      var s       = (rec.alloc_start || '').substring(0, 10);
      var e       = (rec.alloc_end   || '').substring(0, 10);
      var roleU   = String(role).toUpperCase();
      var ctryU   = country ? String(country).toUpperCase() : '';

      /* --- Bill Rate from rate card labour line --- */
      var bill = null;
      var lines = $page.variables.raLabourLinesRaw || [];
      for (var i = 0; i < lines.length; i++) {
        var ll = lines[i];
        var lrole = (ll.role_name || ll.catalogue_role_name || '').toUpperCase();
        if (lrole !== roleU) continue;
        if (ctryU && ll.country && String(ll.country).toUpperCase() !== ctryU) continue;
        if (!covers(ll.effective_start_date, ll.effective_end_date, s, e)) continue;
        if (ll.bill_rate_per_hour != null) { bill = ll.bill_rate_per_hour; break; }
      }

      /* --- Corp Cost from Corporate Rate Master (prefer exact grade match) --- */
      var corps = $page.variables.raCorpRatesRaw || [];
      var cost = null, costNoGrade = null;
      for (var j = 0; j < corps.length; j++) {
        var cr = corps[j];
        if (String(cr.role_name || '').toUpperCase() !== roleU) continue;
        if (ctryU && cr.country_name && String(cr.country_name).toUpperCase() !== ctryU) continue;
        if (!covers(cr.effective_start_date, cr.effective_end_date, s, e)) continue;
        if (cr.cost_per_hr == null) continue;
        if (grade && cr.grade === grade) { cost = cr.cost_per_hr; break; }
        if (costNoGrade == null) costNoGrade = cr.cost_per_hr;
      }
      if (cost == null) cost = costNoGrade;

      var patch = {};
      if (bill != null) patch.bill_rate = String(Math.round(bill * 100) / 100);
      if (cost != null) patch.corp_cost = String(Math.round(cost * 100) / 100);
      if (Object.keys(patch).length) {
        $page.variables.newResourceRecord = Object.assign({}, rec, patch);
      }
    }
  }

  return raResolveRatesChain;
});
