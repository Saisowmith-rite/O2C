/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions', 'vb/ArrayDataProvider2'],
       (ActionChain, Actions, ArrayDataProvider2) => {
  'use strict';

  class loadEstimationDetailChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/getEstimationById',
          uriParams: { id: estimationId }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var rawBody = response.body || {};
        var est = (Array.isArray(rawBody.items) && rawBody.items.length > 0)
          ? rawBody.items[0]
          : rawBody;
        $page.variables.estimation = est;

        var rlsItems = Array.isArray(est.rls) ? est.rls : [];
        $page.variables.rlsADP.data  = rlsItems;
        $page.variables.rlsCount     = rlsItems.length;

        var otherItems = Array.isArray(est.other_costs) ? est.other_costs : [];
        $page.variables.otherCostsADP.data = otherItems;
        $page.variables.otherCostCount     = otherItems.length;

        var volItems = Array.isArray(est.volume_lines) ? est.volume_lines : [];
        $page.variables.volumeLinesADP.data = volItems;

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Load Error',
          message: err.message || 'Failed to load estimation details.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadEstimationDetailChain;
});
