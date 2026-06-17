/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteCorpRateChain extends ActionChain {

    async run(context, { rateId } = {}) {
      const { $page } = context;

      if (!rateId) return;

      try {
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_corp_master/deleteCorpRate',
          uriParams: { rate_id: rateId }
        });

        if (resp.ok || resp.status === 200) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Rate Deleted',
            message: 'Corporate rate deleted successfully.',
            type: 'confirmation', displayMode: 'transient'
          });
          await Actions.callChain(context, { chain: 'fetchCorpRatesChain' });
        } else {
          var body = resp.body || {};
          throw new Error(body.error || body.message || 'HTTP ' + resp.status);
        }
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Delete Failed',
          message: err.message || 'Failed to delete corporate rate.',
          type: 'error', displayMode: 'transient'
        });
      } finally {
        $page.variables.pendingDeleteRateId = null;
        $page.variables.pendingDeleteRateLabel = '';
      }
    }
  }

  return deleteCorpRateChain;
});
