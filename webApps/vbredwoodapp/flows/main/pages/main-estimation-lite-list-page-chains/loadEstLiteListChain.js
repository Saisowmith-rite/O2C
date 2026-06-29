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

      if (f) rows = rows.filter(function (r) { return (r.status || 'Draft') === f; });
      $page.variables.elListADP.data = rows;
    }
  }
  return loadEstLiteListChain;
});
