/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Monthly Estimated Volume edited in the list table — apply the uniform
     volume (and its computed revenue) to every month of the line, persist to
     session, and rebuild the list rows. */
  class uniformVolumeChangedChain extends ActionChain {

    async run(context, { value, updatedFrom, lineIdx } = {}) {
      const { $page } = context;

      /* Mixed lines show the month-average in the same input; only a real user
         edit may flatten the per-month values, never a programmatic refresh. */
      if (updatedFrom && updatedFrom !== 'internal') return;

      var v = (value == null || value === '') ? null : Number(value);
      if (v != null && (isNaN(v) || v < 0)) return;

      var line = $page.variables.volLines[lineIdx];
      if (!line) return;

      var cur = line.uniformVolume;
      if (cur === v) return;

      var rev = v != null ? $page.functions.computeVolRevJS(v, line) : null;
      line.uniformVolume = v;
      line.months.forEach(function (mk) { line.monthly[mk] = { v: v, r: rev, m: false }; });

      $page.functions.saveUniformToSession($page.variables.estimationId, line.line_id, $page.variables.months, v, rev);
      $page.variables.listRowsADP.data = $page.functions.buildListRows($page.variables.volLines, $page.variables.months);
    }
  }

  return uniformVolumeChangedChain;
});
