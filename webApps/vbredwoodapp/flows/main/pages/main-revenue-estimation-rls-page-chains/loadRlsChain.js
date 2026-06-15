/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadRlsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/getRlsByEstimation',
          uriParams: { id: estimationId }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var body   = response.body || {};
        var items  = Array.isArray(body.items) ? body.items : (Array.isArray(body) ? body : []);
        $page.variables.rlsADP.data = items;

        /* Build monthly summary */
        var monthly = Array.isArray(body.monthly_summary) ? body.monthly_summary : [];
        var months  = Array.isArray(body.month_headers)   ? body.month_headers   : [];

        /* Build column definitions: first col is row_label, rest are month cols */
        var cols = [{ headerText: 'Role', field: 'row_label', width: '200px', frozenEdge: 'start' }];
        months.forEach(function(m) {
          cols.push({ headerText: m.label, field: m.field, width: '100px' });
        });
        $page.variables.monthlySummaryColumns = cols;
        $page.variables.monthlySummaryADP.data = monthly;

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Load Error',
          message: err.message || 'Failed to load Resource Loading Sheet.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadRlsChain;
});
