/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class approveFromDetailChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      var rateCardId = $page.variables.rateCardId;
      var status     = ($page.variables.headerRecord && $page.variables.headerRecord.status) || '';
      var actor      = $application.variables.currentEmail || $application.variables.userName;

      if (!rateCardId) return;

      var endpoint, successMsg;
      if (status === 'PendingL1') {
        endpoint   = 'oc_ratecard/approveL1RateCard';
        successMsg = 'Rate card approved at L1. Now pending Finance (L2) approval.';
      } else if (status === 'PendingL2') {
        endpoint   = 'oc_ratecard/approveL2RateCard';
        successMsg = 'Rate card fully approved!';
      } else {
        return;
      }

      try {
        var response = await Actions.callRest(context, {
          endpoint: endpoint,
          uriParams: { id: rateCardId },
          body: {
            actor:    actor,
            comments: (status === 'PendingL1' ? 'L1 Approved' : 'L2 Finance approved') + ' by ' + actor
          }
        });

        if (!response.ok) {
          var b = response.body;
          if (typeof b === 'string') { try { b = JSON.parse(b); } catch(e) {} }
          throw new Error((b && b.error) || 'HTTP ' + response.status);
        }

        document.getElementById('approveDetailDialog').close();

        await Actions.fireNotificationEvent(context, {
          summary: 'Approved',
          message: successMsg,
          type: 'confirmation',
          displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'loadDetailPageChain' });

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

  return approveFromDetailChain;
});
