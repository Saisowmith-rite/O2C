/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveAndSubmitChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      var hdr   = $page.variables.headerRecord;
      var lines = $page.variables.linesArray || [];

      if (!hdr.revenueModel) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Revenue Model is required.', type: 'warning', displayMode: 'transient'
        });
        return;
      }
      if (!hdr.clientId) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Client is required.', type: 'warning', displayMode: 'transient'
        });
        return;
      }
      if (!hdr.opportunityName || !hdr.opportunityName.trim()) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Opportunity Name is required.', type: 'warning', displayMode: 'transient'
        });
        return;
      }
      if (!hdr.currencyCode) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Currency is required.', type: 'warning', displayMode: 'transient'
        });
        return;
      }
      if (!hdr.effectiveStartDate) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Effective Start Date is required.', type: 'warning', displayMode: 'transient'
        });
        return;
      }
      if (!hdr.effectiveEndDate) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Effective End Date is required.', type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var startDt = new Date(hdr.effectiveStartDate);
      var endDt   = new Date(hdr.effectiveEndDate);

      if (endDt <= startDt) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Effective End Date must be after Effective Start Date.', type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var today = new Date();
      var threeMonthsAgo = new Date(today.getFullYear(), today.getMonth() - 3, today.getDate());
      if (startDt < threeMonthsAgo) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Effective Start Date cannot be more than 3 months in the past.', type: 'warning', displayMode: 'transient'
        });
        return;
      }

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
          $page.variables.submitValidationError =
            'Milestone values must sum to Estimated Revenue (' + estRev.toLocaleString() + '). Current sum: ' + lineSum.toLocaleString() + '.';
          document.getElementById('submitValidationDialog').open();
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
        var actor = ($application.variables.currentEmail || $application.variables.userName) || 'VBCS_USER';

        var customersData = $page.variables.customersADP.data || [];
        hdr.clientName = $page.functions.resolveCustomerName(customersData, hdr.clientId);

        var payload = $page.functions.buildPayload(hdr, lines, actor, $page.variables.uomBillableEntries || []);

        var saveResp = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/updateRateCard',
          uriParams: { id: $page.variables.rateCardId },
          body: payload
        });
        if (!saveResp.ok) {
          throw new Error((saveResp.body && saveResp.body.error) || 'Save failed: HTTP ' + saveResp.status);
        }

        // For Draft cards only: updateRateCard leaves status as Draft,
        // so a separate submitRateCard call is needed to transition to PendingL1.
        // For Approved/Rejected/Pending cards: updateRateCard already handles
        // the version bump, snapshot, line replacement, and status → PendingL1.
        // Calling submitRateCard again on a PendingL1 card would fail.
        if (hdr.status === 'Draft' || hdr.status === 'Cancelled') {
          var submitResp = await Actions.callRest(context, {
            endpoint: 'oc_ratecard/submitRateCard',
            uriParams: { id: $page.variables.rateCardId },
            body: {
              actor: actor,
              comments: 'Submitted by ' + actor
            }
          });
          if (!submitResp.ok) {
            throw new Error((submitResp.body && submitResp.body.error) || 'Submit failed: HTTP ' + submitResp.status);
          }
        }

        $page.variables.submitSuccessMsg = (hdr.status === 'Draft' || hdr.status === 'Cancelled')
          ? 'Rate card saved and submitted for L1 approval.'
          : 'Rate card saved as a new version and submitted for L1 approval.';
        document.getElementById('submitSuccessDialog').open();

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to save and submit.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return saveAndSubmitChain;
});
