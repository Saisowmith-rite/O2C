/* Copyright (c) 2026, Oracle and/or its affiliates */
define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var MON = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  function pad2(n) { return (n < 10 ? '0' : '') + n; }
  function ym(raw) {
    var s = String(raw || '').substring(0, 10).split('-');
    return s.length === 3 ? { y: parseInt(s[0], 10), m: parseInt(s[1], 10) } : null;
  }

  /* Builds the month rows between Estimation Start and End, preserving any
     already-entered efforts / Month-1 rates and stamping the live accrual status. */
  class elBuildMonthsChain extends ActionChain {
    async run(context) {
      const { $page } = context;
      var s = ym($page.variables.el_start);
      var e = ym($page.variables.el_end);
      if (!s || !e || (e.y < s.y) || (e.y === s.y && e.m < s.m)) {
        $page.variables.elMonthRows = [];
        $page.variables.elMonthsADP.data = [];
        return;
      }

      // Index existing rows by key + capture Month-1 master rates.
      var existing = $page.variables.elMonthRows || [];
      var byKey = {};
      existing.forEach(function (r) { byKey[r.key] = r; });
      var master = existing[0] || {};
      var statusMap = $page.variables.elAccrualStatusMap || {};

      var rows = [];
      var cy = s.y, cm = s.m, i = 0;
      while (cy < e.y || (cy === e.y && cm <= e.m)) {
        var key = cy + '-' + pad2(cm);
        var ex = byKey[key] || {};
        rows.push({
          key: key, idx: i + 1, label: MON[cm - 1] + ' ' + cy, year: cy, month: cm,
          efforts: (ex.efforts != null && ex.efforts !== '' ? Number(ex.efforts) : null),
          cost_hr: (i === 0 && master.cost_hr != null && master.cost_hr !== '' ? Number(master.cost_hr) : null),
          rate_hr: (i === 0 && master.rate_hr != null && master.rate_hr !== '' ? Number(master.rate_hr) : null),
          total_cost: 0, total_rev: 0, margin: 0,
          total_cost_disp: '', total_rev_disp: '', margin_disp: '',
          accrual_status: statusMap[key] || 'Not Confirmed'
        });
        i++; cm++; if (cm > 12) { cm = 1; cy++; }
      }

      $page.variables.elMonthRows = rows;
      $page.variables.elMonthsADP.data = rows;
      await Actions.callChain(context, { chain: 'elRecalcChain' });
    }
  }
  return elBuildMonthsChain;
});
