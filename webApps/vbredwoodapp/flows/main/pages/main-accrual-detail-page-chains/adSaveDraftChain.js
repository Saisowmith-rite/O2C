/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Saves the accrual draft header via ORDS. For the Capacity model the PM's
   * revenue-source choice (time vs milestone) is persisted.
   */
  class adSaveDraftChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';
      var id = $page.variables.ad_accrualId;

      if (!id) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Unavailable', message: 'No accrual is loaded to save.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var body = { updatedBy: actor, totalResources: $page.variables.ad_resources };
      if ($page.variables.ad_modelKey === 'capacity') {
        body.revenueSource = ($page.variables.capRevSource === 'milestone') ? 'MILESTONE' : 'TIME';
      }

      try {
        const resp = await Actions.callRest(context, {
          endpoint: 'oc_accrual/saveAccrualDraft',
          uriParams: { id: id },
          body: body
        });
        if (!resp.ok) {
          throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        }

        // Milestone model: persist the "Bill This Month" confirmations too.
        if ($page.variables.ad_modelKey === 'milestone') {
          await Actions.callChain(context, { chain: 'saveMilestoneBillingChain' });
        }

        // Capacity model: persist the per-resource Billable / Non-Billable split.
        if ($page.variables.ad_modelKey === 'capacity') {
          await Actions.callChain(context, { chain: 'saveCapacityAdjustChain' });
        }

        // Volume model: persist the per-line ACTUAL VOLUME entered on the Volume
        // Revenue tab so it survives Save Draft / reload.
        if ($page.variables.ad_modelKey === 'volume') {
          await Actions.callChain(context, { chain: 'saveVolActualsChain' });
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Saved', message: 'Accrual draft saved.',
          type: 'confirmation', displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Save Failed', message: err.message || 'Failed to save accrual draft.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return adSaveDraftChain;
});
