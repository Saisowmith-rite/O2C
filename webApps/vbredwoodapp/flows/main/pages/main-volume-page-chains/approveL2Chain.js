/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class approveL2Chain extends ActionChain {

    async run(context, { rateCardId } = {}) {
      const { $page, $application } = context;

      if (!rateCardId) return;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/approveL2RateCard',
          uriParams: { id: rateCardId },
          body: {
            actor: $application.variables.currentEmail || $application.variables.userName,
            comments: 'L2 Finance approved by ' + $application.variables.userName
          }
        });

        if (!response.ok) {
          var b = response.body;
          if (typeof b === 'string') { try { b = JSON.parse(b); } catch(e) {} }
          throw new Error((b && b.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Approved',
          message: 'Rate card fully approved!',
          type: 'confirmation',
          displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'loadRateCardsChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to approve rate card.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return approveL2Chain;
});
