/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveRateCardChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var hdr = $page.variables.headerRecord;

      // ── Header validation ──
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

      // ── Effective date validation ──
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

      var lines = $page.variables.linesArray || [];
      if (lines.length === 0) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'At least one line is required.', type: 'warning', displayMode: 'transient'
        });
        return;
      }

      // Resolve client name from LOV
      var customersData = $page.variables.customersADP.data || [];
      hdr.clientName = $page.functions.resolveCustomerName(customersData, hdr.clientId);

      // Confirm when editing a card that's past Draft — Approved edits create
      // a new version; in-flight edits just reset the approval flow.
      var curStatus = hdr.status;
      var curVersion = hdr.versionNo || hdr.version_no || 1;
      var willResetApproval = $page.variables.isEditMode && $page.variables.rateCardId &&
        (curStatus === 'PendingL1' || curStatus === 'PendingL2' ||
         curStatus === 'Rejected'  || curStatus === 'Approved');
      if (willResetApproval) {
        var msg;
        if (curStatus === 'Approved') {
          msg = 'This Approved rate card (v' + curVersion + ') will be saved as v' +
                (curVersion + 1) + ' and restart approval at PendingL1. ' +
                'The current approved version will be preserved in version history. Continue?';
        } else {
          msg = 'Submit this rate card (currently ' + curStatus + ') for L1 approval? ' +
                'Your edits will be saved and the card will move to PendingL1.';
        }
        if (!window.confirm(msg)) return;
      }

      try {
        var actor = (context.$application && context.$application.variables &&
                     (context.$application.variables.currentEmail ||
                      context.$application.variables.userName)) || 'VBCS_USER';

        var payload = $page.functions.buildPayload(hdr, lines, actor);
        console.log('[saveRateCardChain] Payload:', JSON.stringify(payload));

        var response;
        var isEdit = $page.variables.isEditMode && $page.variables.rateCardId;

        if (isEdit) {
          response = await Actions.callRest(context, {
            endpoint: 'oc_ratecard/updateRateCard',
            uriParams: { id: $page.variables.rateCardId },
            body: payload
          });
        } else {
          response = await Actions.callRest(context, {
            endpoint: 'oc_ratecard/createRateCard',
            body: payload
          });
        }

        console.log('[saveRateCardChain] Response ok:', response.ok,
                     'status:', response.status,
                     'body:', JSON.stringify(response.body));

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var result = response.body;
        if (typeof result === 'string') {
          try { result = JSON.parse(result); } catch(e) { result = {}; }
        }
        result = result || {};

        var createdId = result.rateCardId || result.rate_card_id;

        // On create, switch to edit mode on the same page so the user sees Submit
        // without a full navigation. On edit, reload the detail to refresh status/history.
        if (!isEdit && createdId) {
          $page.variables.rateCardId = createdId;
          $page.variables.isEditMode = true;
          await Actions.callChain(context, { chain: 'loadDetailPageChain' });
        } else if (isEdit) {
          await Actions.callChain(context, { chain: 'loadDetailPageChain' });
        }

        try {
          var msg;
          if (isEdit) {
            msg = 'Rate Card updated.' +
                  (result.resetApproval ? ' Approval flow reset to PendingL1.' : '');
          } else {
            var rcNum = $page.variables.headerRecord && $page.variables.headerRecord.rateCardNumber;
            msg = 'Rate Card created' + (rcNum ? ': ' + rcNum : ' successfully') + '.';
          }
          await Actions.fireNotificationEvent(context, {
            summary: 'Success',
            message: msg,
            type: 'confirmation',
            displayMode: 'transient'
          });
        } catch (notifErr) {
          console.warn('[saveRateCardChain] Notification error (non-fatal):', notifErr);
        }
      } catch (err) {
        console.error('[saveRateCardChain] Error:', err);
        try {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: err.message || 'Failed to create rate card.',
            type: 'error',
            displayMode: 'transient'
          });
        } catch (notifErr2) {
          console.warn('[saveRateCardChain] Error notification also failed:', notifErr2);
          // Show a plain alert as fallback so the user sees something
          alert('Save failed: ' + (err.message || 'Unknown error'));
        }
      }
    }
  }

  return saveRateCardChain;
});
