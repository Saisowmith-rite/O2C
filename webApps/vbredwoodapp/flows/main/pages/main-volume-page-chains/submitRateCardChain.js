/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class submitRateCardChain extends ActionChain {

    async run(context, { rateCardId } = {}) {
      const { $page, $application } = context;

      if (!rateCardId) return;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/submitRateCard',
          uriParams: { id: rateCardId },
          body: {
            actor: $application.variables.currentEmail || $application.variables.userName,
            comments: 'Submitted by ' + ($application.variables.userName || $application.variables.currentEmail || 'PMO')
          }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Submitted',
          message: 'Rate card submitted for L1 approval. Status: ' + response.body.status,
          type: 'confirmation',
          displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'loadRateCardsChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to submit rate card.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return submitRateCardChain;
});
