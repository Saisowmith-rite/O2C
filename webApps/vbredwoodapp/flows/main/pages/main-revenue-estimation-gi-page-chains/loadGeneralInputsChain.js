/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadGeneralInputsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/getGeneralInputs',
          uriParams: { id: estimationId }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var raw  = response.body || {};
        /* collection_feed wraps rows in items[]; reshape into per-field arrays */
        var rows = Array.isArray(raw.items) ? raw.items : (Array.isArray(raw) ? raw : []);
        rows.sort(function(a, b) { return (a.year_index || 0) - (b.year_index || 0); });

        var COL_MAP = {
          travel:        'travel_pct',
          contingency:   'contingency_pct',
          commissions:   'commissions_pct',
          innovFund:     'innovation_fund_pct',
          mgmtOverheads: 'mgmt_overheads_pct',
          sgaCosts:      'sga_costs_pct'
        };

        var vals = JSON.parse(JSON.stringify($page.variables.gi_values || {}));

        Object.keys(COL_MAP).forEach(function(f) {
          if (rows.length > 0) {
            var arr = rows.map(function(r) { return r[COL_MAP[f]] || 0; });
            vals[f] = arr.concat([0, 0, 0, 0, 0, 0]).slice(0, 6);
          }
        });

        $page.variables.gi_values    = vals;
        $page.variables.gi_countries = Array.isArray(raw.applicableCountries) ? raw.applicableCountries : [];
        $page.variables.gi_country   = (Array.isArray(raw.applicableCountries) && raw.applicableCountries.length)
                                         ? String(raw.applicableCountries[0]) : '';

        /* If backend returns year structure info, use it (overrides date computation) */
        if (raw.year_count != null) {
          $page.variables.gi_yearCount = Math.min(5, Math.max(1, Number(raw.year_count)));
        }
        if (raw.has_year0 != null) {
          $page.variables.gi_hasYear0 = Boolean(raw.has_year0);
        }

      } catch (err) {
        console.error('[loadGeneralInputs] failed:', err && (err.message || err));
        await Actions.fireNotificationEvent(context, {
          summary: 'Load Error',
          message: 'Could not load general inputs: ' + (err && err.message ? err.message : String(err)),
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadGeneralInputsChain;
});
