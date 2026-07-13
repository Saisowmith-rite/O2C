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

      /* Requirement: the list cell keeps showing the uniform value the user
         typed even after month-wise tweaks. A month edit therefore only
         replaces uniformVolume when it makes ALL months equal again — that
         common value becomes the new uniform (and is remembered in session);
         while months differ, the typed value is left untouched. */
      var first = (line.monthly[(line.months || [])[0]] || {}).v;
      var allSame = first != null && (line.months || []).every(function (mk) {
        var mv = line.monthly[mk] || {};
        return mv.v != null && Number(mv.v) === Number(first);
      });
      if (allSame) {
        line.uniformVolume = Number(first);
        $page.functions.saveUniformMarkerToSession($page.variables.estimationId, line.line_id, Number(first));
      }

      $page.functions.saveMonthToSession($page.variables.estimationId, line.line_id, monthKey, v, rev);
      $page.variables.detailRowsADP.data = $page.functions.buildDetailRows(line, $page.variables.monthFilter, $page.variables.estimationId);
    }
  }

  return monthVolumeChangedChain;
});
