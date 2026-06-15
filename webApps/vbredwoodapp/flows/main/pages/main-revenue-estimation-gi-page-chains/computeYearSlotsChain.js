/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class computeYearSlotsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var startRaw = $page.variables.startDate;
      var endRaw   = $page.variables.endDate;
      var transRaw = $page.variables.transEndDate;

      /* Self-fetch from backend if dates were not passed as nav params */
      if (!startRaw || !endRaw) {
        try {
          var resp = await Actions.callRest(context, {
            endpoint: 'oc_estimation/getEstimationById',
            uriParams: { id: $page.variables.estimationId }
          });
          if (resp.ok && resp.body) {
            startRaw = resp.body.start_date          || '';
            endRaw   = resp.body.end_date            || '';
            transRaw = resp.body.transition_end_date || '';
          }
        } catch (e) { /* silently continue */ }
      }

      if (!startRaw || !endRaw) {
        $page.variables.gi_hasYear0  = false;
        $page.variables.gi_yearCount = 1;
        return;
      }

      function parseDate(raw) {
        var s = raw.substring(0, 10).split('-');
        return { year: parseInt(s[0], 10), month: parseInt(s[1], 10) };
      }

      function monthsBetween(from, to) {
        return (to.year - from.year) * 12 + (to.month - from.month) + 1;
      }

      var start = parseDate(startRaw);
      var end   = parseDate(endRaw);
      var trans = transRaw ? parseDate(transRaw) : null;

      var totalMonths  = monthsBetween(start, end);
      var transMonths  = trans ? monthsBetween(start, trans) : 0;
      var normalMonths = totalMonths - transMonths;

      $page.variables.gi_hasYear0  = transMonths > 0;
      $page.variables.gi_yearCount = Math.min(5, Math.max(1, Math.ceil(normalMonths / 12)));
    }
  }

  return computeYearSlotsChain;
});
