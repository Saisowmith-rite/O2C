/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Reconfirm — re-opens a Confirmed accrual (status -> Pending Confirmation)
   * via ORDS and records a version-history row. Reloads to reflect the new
   * status, re-enabled Save Draft / Confirm Revenue, and the new version entry.
   */
  class adReconfirmChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';
      var id = $page.variables.ad_accrualId;

      if (!id) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Unavailable', message: 'No accrual is loaded to reconfirm.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }
      if ($page.variables.ad_status !== 'Confirmed') {
        await Actions.fireNotificationEvent(context, {
          summary: 'Not confirmed', message: 'Only a Confirmed accrual can be reconfirmed.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      try {
        const resp = await Actions.callRest(context, {
          endpoint: 'oc_accrual/reconfirmAccrual',
          uriParams: { id: id },
          body: { reopenedBy: actor }
        });
        if (!resp.ok) {
          throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        }

        $page.variables.ad_status = 'Pending Confirmation';
        await Actions.fireNotificationEvent(context, {
          summary: 'Reopened',
          message: 'Accrual re-opened for confirmation (version ' +
                   ((resp.body && resp.body.version) || '') + ').',
          type: 'confirmation', displayMode: 'transient'
        });
        // Reload to refresh status, buttons and version history.
        await Actions.callChain(context, { chain: 'adLoadChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Reconfirm Failed', message: err.message || 'Failed to reconfirm accrual.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return adReconfirmChain;
});
