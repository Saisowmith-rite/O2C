/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadApprovalHistoryChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rcId = $page.variables.rateCardId;
      if (!rcId) {
        $page.variables.approvalsADP = { itemType: 'approvalType', keyAttributes: 'approval_id', data: [] };
        return;
      }

      $page.variables.isFetching = true;

      try {
        /* Module endpoint GET /oc/ratecards/:id/approvals (items_per_page 0) —
           returns the card's complete approval trail in one response. Replaces
           the auto-REST q-filter call, which paged at 25 rows and needed a
           client-side fallback filter. */
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/getRateCardApprovals',
          uriParams: { id: rcId }
        });

        if (!resp.ok) {
          throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        }

        var items = (resp.body && resp.body.items) || [];

        var plain = items.map(function(r) { return Object.assign({}, r); });

        // Reassign whole variable to force VBS to create a fresh ADP instance
        $page.variables.approvalsADP = {
          itemType: 'approvalType',
          keyAttributes: 'approval_id',
          data: plain
        };

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load approval history.',
          type: 'error',
          displayMode: 'transient'
        });
        $page.variables.approvalsADP = { itemType: 'approvalType', keyAttributes: 'approval_id', data: [] };
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadApprovalHistoryChain;
});
