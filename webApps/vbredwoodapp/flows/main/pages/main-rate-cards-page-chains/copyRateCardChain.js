/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class copyRateCardChain extends ActionChain {

    async run(context, { rateCardId } = {}) {
      const { $application } = context;

      if (!rateCardId) return;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/copyRateCard',
          uriParams: { id: rateCardId },
          body: { actor: $application.variables.currentEmail || $application.variables.userName }
        });

        var body = response.body;
        if (typeof body === 'string') {
          try { body = JSON.parse(body); } catch(e) {}
        }

        if (!response.ok) {
          throw new Error((body && body.error) || 'HTTP ' + response.status);
        }

        var newId = (body && (body.rateCardId || body.id)) || null;

        await Actions.fireNotificationEvent(context, {
          summary: 'Copied',
          message: 'Rate card copied successfully.' + (newId ? ' New ID: ' + newId : ''),
          type: 'confirmation',
          displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'loadRateCardsChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to copy rate card.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return copyRateCardChain;
});
