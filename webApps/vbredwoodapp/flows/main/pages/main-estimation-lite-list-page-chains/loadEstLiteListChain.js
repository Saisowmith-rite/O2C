/* Copyright (c) 2026, Oracle and/or its affiliates */
define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Loads the Estimation Lite list from ORDS (oc.estlite); falls back to the
     in-memory app store when the endpoint isn't deployed yet. */
  class loadEstLiteListChain extends ActionChain {
    async run(context) {
      const { $page, $application } = context;
      var ORDS_BASE = $application.variables.ordsBaseUrl;
      var f = $page.variables.elStatusFilter;
      var rows = null;

      try {
        var resp = await fetch(ORDS_BASE + '/oc/estlite/estimations?nocache=' + Date.now(),
          { credentials: 'include', headers: { 'Accept': 'application/json' } });
        if (resp.ok) {
          var body = await resp.json();
          rows = ((body && body.items) || []).map(function (r) {
            return {
              ref: r.ref, client: r.client_name, opportunity: r.opportunity_name,
              project: r.project_name, model: r.revenue_model, currency: r.currency_code,
              start: r.start_date, end: r.end_date, version: r.version, status: r.status
            };
          });
        }
      } catch (e) { /* fall back below */ }

      if (rows === null) {
        // Fallback: in-memory app store (Phase A behaviour / pre-deploy).
        rows = ($application.variables.estLiteRecords || []).slice();
      }

      function yr(raw) {
        var s = String(raw || '').substring(0, 4);
        var n = parseInt(s, 10);
        return isNaN(n) ? null : n;
      }

      // Build the Year dropdown from every year each estimation spans
      // (start year … end year), so multi-year estimations list under each.
      var yearSet = {};
      rows.forEach(function (r) {
        var ys = yr(r.start), ye = yr(r.end) || yr(r.start);
        if (ys == null) return;
        if (ye == null || ye < ys) ye = ys;
        for (var y = ys; y <= ye; y++) yearSet[y] = true;
      });
      var years = Object.keys(yearSet).map(Number).sort(function (a, b) { return b - a; });
      var yearOpts = [{ value: '', label: 'All Years' }];
      years.forEach(function (y) { yearOpts.push({ value: String(y), label: String(y) }); });
      $page.variables.elYearOptionsADP.data = yearOpts;

      // Apply filters.
      var yf = parseInt($page.variables.elYearFilter, 10);
      if (!isNaN(yf)) {
        rows = rows.filter(function (r) {
          var ys = yr(r.start), ye = yr(r.end) || ys;
          if (ys == null) return false;
          if (ye == null || ye < ys) ye = ys;
          return yf >= ys && yf <= ye;
        });
      }
      if (f) rows = rows.filter(function (r) { return (r.status || 'Draft') === f; });
      $page.variables.elListADP.data = rows;
    }
  }
  return loadEstLiteListChain;
});
