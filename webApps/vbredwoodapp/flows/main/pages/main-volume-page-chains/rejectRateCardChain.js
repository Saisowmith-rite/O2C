/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class rejectRateCardChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      var rateCardId = $page.variables.rejectTargetId;
      var comments = ($page.variables.rejectComments || '').trim();

      if (!rateCardId) return;

      if (!comments) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Please provide rejection comments.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/rejectRateCard',
          uriParams: { id: rateCardId },
          body: {
            actor: $application.variables.currentEmail || $application.variables.userName,
            comments: comments
          }
        });

        if (!response.ok) {
          var b = response.body;
          if (typeof b === 'string') { try { b = JSON.parse(b); } catch(e) {} }
          throw new Error((b && b.error) || 'HTTP ' + response.status);
        }

        $page.variables.rejectDialogOpen  = false;
        $page.variables.rejectTargetId    = null;
        $page.variables.rejectComments    = '';

        await Actions.callChain(context, { chain: 'loadRateCardsChain' });

        $page.variables.rejectSuccessMsg          = 'Rate card has been rejected. The submitter will be notified.';
        $page.variables.rejectSuccessDialogOpen   = true;
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to reject rate card.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return rejectRateCardChain;
});
