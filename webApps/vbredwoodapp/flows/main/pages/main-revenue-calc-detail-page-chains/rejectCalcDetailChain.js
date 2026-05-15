/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class rejectCalcDetailChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var calcId = $page.variables.calcRecord.calcId;
      var comments = $page.variables.rejectComments;

      if (!calcId) return;

      if (!comments || comments.trim() === '') {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Please enter a rejection reason.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      // Close dialog first
      document.getElementById('rejectDialog').close();

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_revenuecalc/rejectRevenueCalc',
          uriParams: { id: calcId },
          body: { actor: 'VBCS_USER', comments: comments }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Calculation rejected.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        // Reload to reflect new status
        var detResp = await Actions.callRest(context, {
          endpoint: 'oc_revenuecalc/getRevenueCalcById',
          uriParams: { id: calcId }
        });
        if (detResp.ok) {
          $page.variables.calcRecord.status = detResp.body.status || 'Rejected';
          $page.variables.calcRecord.rejectionReason = detResp.body.rejection_reason || comments;
        }

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to reject calculation.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return rejectCalcDetailChain;
});
