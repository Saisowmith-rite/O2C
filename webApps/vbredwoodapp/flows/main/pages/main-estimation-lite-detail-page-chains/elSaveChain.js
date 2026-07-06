/* Copyright (c) 2026, Oracle and/or its affiliates */
define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  function pad3(n) { return ('000' + n).slice(-3); }

  /* Persists the Estimation Lite via the ORDS module (oc.estlite). Also mirrors
     to the in-memory app store so the list/edit work if ORDS isn't deployed yet.
     Returns { saved }. */
  class elSaveChain extends ActionChain {
    async run(context) {
      const { $page, $application } = context;

      // Required fields — inline via the header's oj-validation-group.
      if (!$page.functions.checkValidationGroup('elTracker')) {
        return { saved: false };
      }

      if (!$page.variables.el_client || !$page.variables.el_opp || !$page.variables.el_project
          || !$page.variables.el_currency || !$page.variables.el_start || !$page.variables.el_end) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Missing details',
          message: 'Client, Opportunity, Project, Currency and both dates are required.',
          type: 'warning', displayMode: 'transient'
        });
        return { saved: false };
      }

      const { $application: $app } = context;
      var num = function (v) { return (v == null || v === '') ? null : (isNaN(Number(v)) ? null : Number(v)); };

      // ── Persist to ORDS (oc.estlite). If it fails, fall back to app-store only. ──
      var ORDS_BASE = $application.variables.ordsBaseUrl;
      var actor = ($app && $app.variables && $app.variables.currentEmail) || 'VBCS';
      var monthsPayload = ($page.variables.elMonthRows || []).map(function (r) {
        var p = String(r.key || '').split('-');
        return {
          periodYear: parseInt(p[0], 10), periodMonth: parseInt(p[1], 10),
          efforts: num(r.efforts), costPerHr: num(r.cost_hr), ratePerHr: num(r.rate_hr)
        };
      });
      var ordsBody = {
        ref: $page.variables.el_ref || null,
        clientName: $page.variables.el_client, clientId: num($page.variables.el_clientId),
        opportunityCode: $page.variables.el_oppId, opportunityName: $page.variables.el_opp,
        projectId: num($page.variables.el_projPk), projectNumber: $page.variables.el_projId,
        projectName: $page.variables.el_project,
        revenueModel: $page.variables.el_model || 'Milestone',
        currencyCode: $page.variables.el_currency,
        startDate: String($page.variables.el_start).substring(0, 10),
        endDate: String($page.variables.el_end).substring(0, 10),
        version: $page.variables.el_version || 'v0.1',
        status: $page.variables.el_status || 'Draft',
        user: actor, months: monthsPayload
      };
      try {
        var resp = await fetch(ORDS_BASE + '/oc/estlite/estimations', {
          method: 'POST', credentials: 'include',
          headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
          body: JSON.stringify(ordsBody)
        });
        if (resp.ok) {
          var j = await resp.json();
          if (j && j.ref) $page.variables.el_ref = j.ref;
        }
      } catch (e) { /* fall back to app store */ }

      var records = ($application.variables.estLiteRecords || []).slice();
      var ref = $page.variables.el_ref;
      if (!ref) {
        ref = 'ESTL-' + new Date().getFullYear() + '-' + pad3(records.length + 1);
        $page.variables.el_ref = ref;
      }

      var rec = {
        ref: ref,
        client: $page.variables.el_client,
        opportunity: $page.variables.el_opp,
        oppId: $page.variables.el_oppId,
        project: $page.variables.el_project,
        projId: $page.variables.el_projId,
        projPk: $page.variables.el_projPk,
        model: $page.variables.el_model || 'Milestone',
        currency: $page.variables.el_currency,
        start: $page.variables.el_start,
        end: $page.variables.el_end,
        version: $page.variables.el_version || 'v0.1',
        status: $page.variables.el_status || 'Draft',
        months: ($page.variables.elMonthRows || []).map(function (r) {
          return { key: r.key, label: r.label, efforts: r.efforts, cost_hr: r.cost_hr, rate_hr: r.rate_hr };
        })
      };

      var idx = records.findIndex(function (r) { return r.ref === ref; });
      if (idx >= 0) records[idx] = rec; else records.push(rec);
      $application.variables.estLiteRecords = records;

      await Actions.fireNotificationEvent(context, {
        summary: 'Saved',
        message: 'Estimation Lite ' + ref + ' saved (' + rec.status + ').',
        type: 'confirmation', displayMode: 'transient'
      });
      return { saved: true };
    }
  }
  return elSaveChain;
});
