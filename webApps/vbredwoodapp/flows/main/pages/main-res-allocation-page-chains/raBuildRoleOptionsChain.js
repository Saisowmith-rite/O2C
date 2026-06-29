/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class raBuildRoleOptionsChain extends ActionChain {

    /* Filters the Add-Resource "Client Role" dropdown to the rate-card labour-line
     * roles valid for the selected Country and allocation window:
     *   - labour line country  === selected country
     *   - labour line effective_start_date <= Allocation Start Date
     *   - labour line effective_end_date   >= Allocation End Date
     * Labour lines that omit country/dates are not filtered out (graceful degrade).
     * If the currently selected role drops out of the list it is cleared along with
     * the auto-populated rates; otherwise the rates are re-resolved for the new
     * country/date window via raResolveRatesChain. */
    async run(context) {
      const { $page } = context;
      var lines   = $page.variables.raLabourLinesRaw || [];
      var rec     = $page.variables.newResourceRecord || {};
      var country = rec.country;
      var s       = (rec.alloc_start || '').substring(0, 10);
      var e       = (rec.alloc_end   || '').substring(0, 10);

      var seen = {}, opts = [];
      lines.forEach(function (ll) {
        var c = ll.country;
        if (country && c && String(c).toUpperCase() !== String(country).toUpperCase()) { return; }
        if (s && ll.effective_start_date && ll.effective_start_date > s) { return; }
        if (e && ll.effective_end_date   && ll.effective_end_date   < e) { return; }
        var nm = ll.role_name || ll.catalogue_role_name || '';
        if (nm && !seen[nm]) { seen[nm] = true; opts.push({ value: nm, label: nm }); }
      });
      opts.sort(function (a, b) { return a.label.localeCompare(b.label); });
      $page.variables.roleOptionsADP.data = opts;

      var cur = rec.client_role;
      var stillValid = cur && opts.some(function (o) { return o.value === cur; });
      if (cur && !stillValid) {
        // Selected role no longer valid for this country/date window — clear it + rates.
        $page.variables.newResourceRecord = Object.assign({}, rec, {
          client_role: '', bill_rate: '', corp_cost: ''
        });
      } else if (stillValid) {
        // Role still valid — re-resolve the rates for the new country/date window.
        await Actions.callChain(context, { chain: 'raResolveRatesChain' });
      }
    }
  }

  return raBuildRoleOptionsChain;
});
