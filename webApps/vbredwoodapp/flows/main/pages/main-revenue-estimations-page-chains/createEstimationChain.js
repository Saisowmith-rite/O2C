/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class createEstimationChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      var client      = $page.variables.newEst_client;
      var opportunity = $page.variables.newEst_opportunity;
      var model       = $page.variables.newEst_model;
      var currency    = $page.variables.newEst_currency;

      if (!client || !opportunity || !model || !currency) return;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/createEstimation',
          body: {
            client_name:      client,
            opportunity_name: opportunity,
            revenue_model:    model,
            currency_code:    currency,
            created_by:       $application.variables.currentEmail || $application.variables.userName || ''
          }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var newId = response.body && response.body.estimation_id;

        $page.variables.newEst_client      = '';
        $page.variables.newEst_opportunity = '';
        $page.variables.newEst_model       = null;
        $page.variables.newEst_currency    = null;

        if (newId) {
          await Actions.navigateToPage(context, {
            page: 'main-revenue-estimation-detail',
            params: { estimationId: newId }
          });
        } else {
          await Actions.callChain(context, { chain: 'loadEstimationsChain' });
        }

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to create estimation.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return createEstimationChain;
});
