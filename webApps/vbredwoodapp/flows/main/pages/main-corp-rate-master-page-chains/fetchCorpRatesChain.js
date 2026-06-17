/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCorpRatesChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_corp_master/listCorpRates'
        });

        if (response.ok) {
          var rates = response.body.items || [];
          $page.variables.allCorpRates = rates;
          $page.variables.corpRatesADP.data = rates;
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to fetch corporate rates: ' + response.statusText,
            type: 'error', displayMode: 'transient'
          });
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load corporate rates.',
          type: 'error', displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return fetchCorpRatesChain;
});
