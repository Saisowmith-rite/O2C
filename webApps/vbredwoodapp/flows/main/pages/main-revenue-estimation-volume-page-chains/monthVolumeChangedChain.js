/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Estimated Volume edited for a single month in the detail table — compute
     that month's revenue, persist to session, and rebuild the detail rows. */
  class monthVolumeChangedChain extends ActionChain {

    async run(context, { value, monthKey } = {}) {
      const { $page } = context;

      var v = (value == null || value === '') ? null : Number(value);
      if (v != null && (isNaN(v) || v < 0)) return;

      var line = $page.variables.volLines[$page.variables.selectedLineIdx];
      if (!line) return;

      var cur = (line.monthly[monthKey] || {}).v;
      if (cur === v) return;

      var rev = v != null ? $page.functions.computeVolRevJS(v, line) : null;
      line.monthly[monthKey] = { v: v, r: rev, m: true };

      $page.functions.saveMonthToSession($page.variables.estimationId, line.line_id, monthKey, v, rev);
      $page.variables.detailRowsADP.data = $page.functions.buildDetailRows(line, $page.variables.monthFilter, $page.variables.estimationId);
    }
  }

  return monthVolumeChangedChain;
});
