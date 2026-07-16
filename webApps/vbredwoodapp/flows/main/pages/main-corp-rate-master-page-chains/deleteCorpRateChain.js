/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteCorpRateChain extends ActionChain {

    async run(context, { rateId } = {}) {
      const { $page } = context;

      if (!rateId) return;

      var actor = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
      var rateRow = ($page.variables.allCorpRates || []).find(function(r){ return r.rate_id === rateId; });
      var rateLabel = rateRow ? rateRow.role_name + ' (' + (rateRow.country_name || '') + ')' : String(rateId);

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

          try {
            await Actions.callRest(context, {
              endpoint: 'oc_masters/createCustomerAudit',
              body: {
                entityType:  'Rate',
                entityId:    rateId,
                entityName:  rateLabel,
                action:      'Deleted',
                oldValue:    rateRow ? 'Cost/Month: ' + rateRow.cost_per_month + ' | Margin: ' + rateRow.margin_pct + '% | Start: ' + rateRow.effective_start_date + ' | End: ' + (rateRow.effective_end_date || '') : null,
                newValue:    null,
                performedBy: actor
              }
            });
          } catch (e) { console.warn('[audit] Failed to log rate delete:', e); }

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
