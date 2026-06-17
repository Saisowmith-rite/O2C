/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class toggleCorpRateStatusChain extends ActionChain {

    async run(context, { rateId, currentStatus } = {}) {
      const { $page } = context;

      if (!rateId) return;

      var newStatus = currentStatus === 'Active' ? 'Inactive' : 'Active';
      var actor = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';

      try {
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_corp_master/updateCorpRate',
          uriParams: { rate_id: rateId },
          body: { status: newStatus, updatedBy: actor }
        });

        if (resp.ok) {
          await Actions.callChain(context, { chain: 'fetchCorpRatesChain' });
        } else {
          throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        }
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to update rate status.',
          type: 'error', displayMode: 'transient'
        });
      } finally {
        $page.variables.pendingToggleRateId = null;
      }
    }
  }

  return toggleCorpRateStatusChain;
});
