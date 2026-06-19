/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Rebuild the calculation table for the currently-selected period. */
  function buildRows(volLinesData, period) {
    return (volLinesData || []).map(function(line) {
      var m = (line.monthly && line.monthly[period]) || null;
      var estVol = m && m.est_volume != null ? Number(m.est_volume) : null;
      var estRev = (m && m.est_revenue != null) ? Number(m.est_revenue)
                 : (estVol != null && line.rate != null) ? estVol * Number(line.rate)
                 : null;
      return {
        line_id:         line.line_id,
        item_name:       line.item_name || '—',
        unit_name:       line.unit_name || '—',
        baseline_volume: line.baseline_volume != null ? Number(line.baseline_volume) : null,
        rate:            line.rate != null ? Number(line.rate) : null,
        est_volume:      estVol,
        est_revenue:     estRev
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
