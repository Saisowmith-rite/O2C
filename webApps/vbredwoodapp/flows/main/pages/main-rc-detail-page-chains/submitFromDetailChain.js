/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class submitFromDetailChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      var rateCardId = $page.variables.rateCardId;
      if (!rateCardId) return;

      var hdr   = $page.variables.headerRecord || {};
      var lines = $page.variables.linesArray   || [];

      if (lines.length === 0) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'At least one line is required.', type: 'warning', displayMode: 'transient'
        });
        return;
      }

      if (hdr.revenueModel === 'Capacity' || hdr.revenueModel === 'Milestone') {
        var lineSum = lines.reduce((sum, ln) => sum + (Number(ln.fixedAmount) || 0), 0);
        var estRev  = Number(hdr.estimatedRevenue) || 0;
        if (Math.abs(lineSum - estRev) > 0.001) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Validation',
            message: 'Milestone values must sum to Estimated Revenue (' + estRev.toLocaleString() + '). Current sum: ' + lineSum.toLocaleString() + '.',
            type: 'warning', displayMode: 'transient'
          });
          return;
        }

        var names  = lines.map(ln => (ln.itemName || '').trim().toLowerCase());
        var hasDup = names.some((n, i) => n && names.indexOf(n) !== i);
        if (hasDup) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Validation', message: 'Milestone names must be unique.', type: 'warning', displayMode: 'transient'
          });
          return;
        }
      }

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

        $page.variables.submitSuccessMsg = 'Rate card submitted for L1 approval.';
        document.getElementById('submitSuccessDialog').open();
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

  return submitFromDetailChain;
});
