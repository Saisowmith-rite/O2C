/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class cancelRateCardChain extends ActionChain {

    async run(context, { rateCardId } = {}) {
      const { $page, $application } = context;

      if (!rateCardId) return;

      var comments = ($page.variables.cancelComments || '').trim();
      if (!comments) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Please provide a cancellation reason.',
          type: 'warning',
          displayMode: 'transient'
        });
        $page.variables.cancelConfirmDialogOpen = true;
        return;
      }

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/cancelRateCard',
          uriParams: { id: rateCardId },
          body: {
            actor:    $application.variables.currentEmail || $application.variables.userName,
            comments: comments
          }
        });

        if (!response.ok) {
          var b = response.body;
          if (typeof b === 'string') { try { b = JSON.parse(b); } catch(e) {} }
          throw new Error((b && b.error) || 'HTTP ' + response.status);
        }

        await Actions.callChain(context, { chain: 'loadRateCardsChain' });

        $page.variables.cancelSuccessMsg          = 'Rate card has been cancelled successfully.';
        $page.variables.cancelSuccessDialogOpen   = true;
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to cancel rate card.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return cancelRateCardChain;
});
