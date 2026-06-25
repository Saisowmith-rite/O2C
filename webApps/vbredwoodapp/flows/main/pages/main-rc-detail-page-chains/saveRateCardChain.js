/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveRateCardChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var hdr = $page.variables.headerRecord;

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
      if (!hdr.opportunityId && (!hdr.opportunityName || !hdr.opportunityName.trim())) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Opportunity is required.', type: 'warning', displayMode: 'transient'
        });
        return;
      }
      if (!hdr.opportunityId && hdr.opportunityName && hdr.opportunityName.trim()) {
        if (!hdr.clientId) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Validation', message: 'Select a Client before saving — it is required to create the new opportunity.', type: 'warning', displayMode: 'transient'
          });
          return;
        }
        try {
          var actor0 = (context.$application && context.$application.variables &&
                       (context.$application.variables.currentEmail || context.$application.variables.userName)) || 'VBCS_USER';
          var oppCreate = await Actions.callRest(context, {
            endpoint: 'oc_masters/createOpportunity',
            body: {
              opportunityName: hdr.opportunityName.trim(),
              clientId: Number(hdr.clientId),
              status: 'Open',
              createdBy: actor0,
              rateCardId: ($page.variables.isEditMode && $page.variables.rateCardId) ? Number($page.variables.rateCardId) : null
            }
          });
          var oppBody = oppCreate.body;
          if (typeof oppBody === 'string') { try { oppBody = JSON.parse(oppBody); } catch(e) { oppBody = {}; } }
          oppBody = oppBody || {};
          if (!oppCreate.ok) {
            throw new Error(oppBody.error || 'Failed to create opportunity.');
          }
          var newOppId = oppBody.opportunityId;
          if (newOppId) {
            hdr.opportunityId = newOppId;
            $page.variables.headerRecord.opportunityId = newOppId;
            Actions.callRest(context, { endpoint: 'oc_lov/lovOpportunities' }).then(function(r) {
              if (r.ok) $page.variables.opportunitiesADP.data = r.body.items || [];
            });
          }
        } catch (oppErr) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error', message: oppErr.message || 'Could not create opportunity.', type: 'error', displayMode: 'transient'
          });
          return;
        }
      }
      if (hdr.contractNumber && hdr.contractNumber.trim() && /[<>"`;]/.test(hdr.contractNumber)) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Contract Number contains invalid characters. Characters < > " ` ; are not allowed.', type: 'warning', displayMode: 'transient'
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

      var lines = $page.variables.linesArray || [];

      /* For Capacity/Milestone: derive estimated_revenue from the live milestone
         amounts BEFORE buildPayload runs. This ensures updateRateCard writes the
         correct value to oc_rate_card.estimated_revenue, so loadDetailPageChain
         reads it correctly after save — no stale 88,000 ever again. */
      if (hdr.revenueModel === 'Capacity' || hdr.revenueModel === 'Milestone') {
        var milestoneTotal = lines.reduce(function(sum, ln) {
          return sum + (Number(ln.fixedAmount) || 0);
        }, 0);
        hdr.estimatedRevenue = milestoneTotal;
        $page.variables.headerRecord.estimatedRevenue = milestoneTotal;
        if (milestoneTotal > 0) {
          lines = lines.map(function(ln) {
            return Object.assign({}, ln, {
              percentOfTotal: parseFloat(((Number(ln.fixedAmount) || 0) / milestoneTotal * 100).toFixed(3))
            });
          });
        }
      }

      var customersData = $page.variables.customersADP.data || [];
      hdr.clientName = $page.functions.resolveCustomerName(customersData, hdr.clientId);

      var curStatus  = hdr.status;
      var curVersion = hdr.versionNo || 1;
      var willResetApproval = $page.variables.isEditMode && $page.variables.rateCardId &&
        (curStatus === 'PendingL1' || curStatus === 'PendingL2' ||
         curStatus === 'Rejected'  || curStatus === 'Approved');
      if (willResetApproval) {
        if (!$page.variables.saveConfirmPending) {
          var msg;
          if (curStatus === 'Approved') {
            msg = 'This Approved rate card (v' + curVersion + ') will be saved as v' +
                  (curVersion + 1) + '. The approved version will be preserved in version history.';
          } else {
            msg = 'Saving this rate card (currently ' + curStatus + ') will reset the approval cycle to PendingL1. ' +
                  'Your edits will be saved and the card will move to PendingL1.';
          }
          $page.variables.saveConfirmMsg = msg;
          $page.variables.saveConfirmPending = true;
          document.getElementById('confirmSaveDialog').open();
          return;
        }
        $page.variables.saveConfirmPending = false;
      }

      try {
        var actor = (context.$application && context.$application.variables &&
                     (context.$application.variables.currentEmail ||
                      context.$application.variables.userName)) || 'VBCS_USER';

        var payload = $page.functions.buildPayload(hdr, lines, actor, $page.variables.uomBillableEntries || []);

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

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var result = response.body;
        if (typeof result === 'string') {
          try { result = JSON.parse(result); } catch(e) { result = {}; }
        }
        result = result || {};

        var createdId = result.rateCardId || result.rate_card_id;
        var savedRcId = isEdit ? $page.variables.rateCardId : createdId;
        var rcModel   = hdr.revenueModel || '';

        /* For Capacity/Milestone RCs, sync estimated_revenue, percent_of_total,
           and recompute PNL for all linked estimations. Non-fatal. */
        if (savedRcId && (rcModel === 'Capacity' || rcModel === 'Milestone')) {
          try {
            var syncResp = await fetch('https://ords-sit.rite.digital/ords/o2c_uat/oc/ratecards/' + savedRcId + '/sync-milestone-pnl', {
              method: 'POST', credentials: 'include',
              headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
              body: JSON.stringify({ user: actor })
            });
            if (syncResp.ok) {
              /* estimated_revenue is now correct in DB via updateRateCard payload;
                 this call is for PNL recomputation on linked estimations only. */
              await syncResp.json();
            }
          } catch (syncErr) {
            console.warn('[saveRateCardChain] sync-milestone-pnl non-fatal:', syncErr && syncErr.message);
          }
        }

        if (!isEdit && createdId) {
          $page.variables.rateCardId  = createdId;
          $page.variables.isEditMode  = true;
          if (window._pendingAdditionalInfo) {
            try {
              await Actions.callRest(context, {
                endpoint: 'oc_ratecard/saveAdditionalInfo',
                uriParams: { id: createdId },
                body: window._pendingAdditionalInfo
              });
            } catch (e) {
              console.warn('[saveRateCardChain] Could not save pending additional info:', e.message);
            }
            window._pendingAdditionalInfo = null;
          }
          await Actions.callChain(context, { chain: 'loadDetailPageChain' });
        } else if (isEdit) {
          await Actions.callChain(context, { chain: 'loadDetailPageChain' });
        }

        var notifMsg;
        if (isEdit) {
          notifMsg = 'Rate Card updated.' + (result.resetApproval ? ' Approval flow reset to PendingL1.' : '');
        } else {
          var rcNum = $page.variables.headerRecord && $page.variables.headerRecord.rateCardNumber;
          notifMsg = 'Rate Card created' + (rcNum ? ': ' + rcNum : ' successfully') + '.';
        }
        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: notifMsg,
          type: 'confirmation',
          displayMode: 'transient'
        });

      } catch (err) {
        console.error('[saveRateCardChain] Error:', err);
        try {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: err.message || 'Failed to save rate card.',
            type: 'error',
            displayMode: 'transient'
          });
        } catch (notifErr) {
          alert('Save failed: ' + (err.message || 'Unknown error'));
        }
      }
    }
  }

  return saveRateCardChain;
});
