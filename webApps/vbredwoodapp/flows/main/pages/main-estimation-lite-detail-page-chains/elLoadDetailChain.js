/* Copyright (c) 2026, Oracle and/or its affiliates */
define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class elLoadDetailChain extends ActionChain {
    async run(context) {
      const { $page, $application } = context;

      // ── Load LOVs in parallel ──
      var custRes, oppRes, projRes, ccyRes;
      try {
        var results = await Promise.all([
          Actions.callRest(context, { endpoint: 'oc_lov/lovActiveCustomers' }),
          Actions.callRest(context, { endpoint: 'oc_lov/lovOpportunities' }),
          Actions.callRest(context, { endpoint: 'oc_accrual/getAccrualProjects' }),
          Actions.callRest(context, { endpoint: 'oc_lov/lovActiveCurrencies' })
        ]);
        custRes = results[0]; oppRes = results[1]; projRes = results[2]; ccyRes = results[3];
      } catch (e) { /* leave empty */ }

      var custs = (custRes && custRes.ok && custRes.body.items) ? custRes.body.items : [];
      $page.variables.elClientOptionsADP.data = custs.map(function (c) {
        return { value: c.customer_name, label: c.customer_name };
      });

      var opps = (oppRes && oppRes.ok && oppRes.body.items) ? oppRes.body.items : [];
      $page.variables.elAllOpps = opps;

      var projs = (projRes && projRes.ok && projRes.body.items) ? projRes.body.items : [];
      $page.variables.elAllProjects = projs;

      var ccys = (ccyRes && ccyRes.ok && ccyRes.body.items) ? ccyRes.body.items : [];
      $page.variables.elCurrencyOptionsADP.data = ccys.map(function (c) {
        return { value: c.currency_code, label: c.currency_code };
      });

      // ── New vs. Edit ──
      var editId = $application.variables.estLiteEditId || '';
      if (!editId) {
        // New: defaults
        $page.variables.el_ref = '';
        $page.variables.el_version = 'v0.1';
        $page.variables.el_status = 'Draft';
        $page.variables.el_model = 'Milestone';
        $page.variables.elMonthRows = [];
        $page.variables.elMonthsADP.data = [];
        $page.variables.elAccrualStatusMap = {};
        return;
      }

      // Edit: prefer ORDS (oc.estlite); fall back to the in-memory store.
      var rec = null;
      try {
        var ORDS_BASE = $application.variables.ordsBaseUrl;
        var resp = await fetch(ORDS_BASE + '/oc/estlite/estimations/' + encodeURIComponent(editId) +
          '?nocache=' + Date.now(), { credentials: 'include', headers: { 'Accept': 'application/json' } });
        if (resp.ok) {
          var b = await resp.json();
          var h = b && b.header;
          if (h) {
            var MON = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
            rec = {
              ref: h.ref, client: h.clientName, opportunity: h.opportunityName, oppId: h.opportunityCode,
              project: h.projectName, projId: h.projectNumber, projPk: h.projectId,
              model: h.revenueModel || 'Milestone', currency: h.currencyCode,
              start: h.startDate, end: h.endDate, version: h.version, status: h.status,
              months: (b.months || []).map(function (m) {
                var pad = (m.periodMonth < 10 ? '0' : '') + m.periodMonth;
                return {
                  key: m.periodYear + '-' + pad, label: MON[m.periodMonth - 1] + ' ' + m.periodYear,
                  efforts: m.efforts, cost_hr: m.costPerHr, rate_hr: m.ratePerHr
                };
              })
            };
          }
        }
      } catch (e) { /* fall back below */ }

      if (!rec) {
        rec = ($application.variables.estLiteRecords || []).find(function (r) { return r.ref === editId; });
      }
      if (!rec) { return; }
      $page.variables.el_ref = rec.ref;
      $page.variables.el_version = rec.version || 'v0.1';
      $page.variables.el_status = rec.status || 'Draft';
      $page.variables.el_model = rec.model || 'Milestone';
      $page.variables.el_currency = rec.currency || '';
      // Seed saved month rows first so elBuildMonthsChain (fired by date set) merges efforts/rates.
      $page.variables.elMonthRows = (rec.months || []).slice();
      // Setting client → opp → project fires the cascade chains; dates rebuild the grid.
      $page.variables.el_client = rec.client || '';
      $page.variables.el_opp = rec.opportunity || '';
      $page.variables.el_project = rec.project || '';
      $page.variables.el_start = rec.start || '';
      $page.variables.el_end = rec.end || '';
    }
  }
  return elLoadDetailChain;
});
