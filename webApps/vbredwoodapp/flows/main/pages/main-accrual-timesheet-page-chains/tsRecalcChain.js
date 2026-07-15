/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class tsRecalcChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var rows = $page.variables.tsRows || [];
      var sym = $page.variables.tsCurrencySym || '';

      /* Capacity: total hours are fixed — when Billable changes, Non-Billable is
         re-derived as (total − billable) so billed + unbilled stays constant. */
      if ($page.variables.tsCapacityModel) {
        var changed = false;
        rows.forEach(function (r) {
          var tot = (r.total != null) ? Number(r.total) : ((Number(r.billable) || 0) + (Number(r.nonbill) || 0));
          var bil = Number(r.billable) || 0;
          if (bil > tot) { bil = tot; r.billable = tot; }   // can't bill more than the fixed total
          var nb = Math.round((tot - bil) * 100) / 100;
          if (nb < 0) nb = 0;
          if (Number(r.nonbill) !== nb) { r.nonbill = nb; changed = true; }
        });
        if (changed) {
          // Reassign so the read-only Non-Billable cells refresh in the grid.
          $page.variables.tsRows = rows.slice();
          $page.variables.tsRowsADP.data = $page.variables.tsRows;
        }
      }

      var total = rows.reduce(function (sum, r) {
        return sum + ((Number(r.billable) || 0) * (Number(r.rate_num) || 0));
      }, 0);
      $page.variables.tsTotalDisplay = sym + total.toLocaleString('en-US');
    }
  }

  return tsRecalcChain;
});
