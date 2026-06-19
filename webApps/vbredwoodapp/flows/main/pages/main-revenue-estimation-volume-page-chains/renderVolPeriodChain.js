/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Rebuild the calculation table for the currently-selected period. */
  function buildRows(volLinesData, period) {
    return (volLinesData || []).map(function(line) {
      var m = (line.monthly && line.monthly[period]) || null;
      return {
        line_id:         line.line_id,
        item_name:       line.item_name || '—',
        unit_name:       line.unit_name || '—',
        baseline_volume: null,
        est_volume:      m && m.est_volume  != null ? Number(m.est_volume)  : null,
        est_revenue:     m && m.est_revenue != null ? Number(m.est_revenue) : null
      };
    });
  }

  class renderVolPeriodChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var period       = $page.variables.selectedPeriod;
      var volLinesData = $page.variables.volLinesData || [];
      $page.variables.volRowsADP.data = buildRows(volLinesData, period);
    }
  }

  return renderVolPeriodChain;
});
