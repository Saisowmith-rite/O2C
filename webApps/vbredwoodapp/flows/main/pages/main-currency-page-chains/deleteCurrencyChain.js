/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteCurrencyChain extends ActionChain {

    async run(context, { currencyId } = {}) {
      const { $page } = context;

      if (!currencyId) return;

      var actor      = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
      var currRow    = ($page.variables.allCurrencies || []).find(function(c) { return c.currency_id === currencyId; });
      // Currencies are identified by their country on the audit page.
      var currLabel  = currRow ? (currRow.country_name || currRow.currency_code) : String(currencyId);

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/deleteCurrency',
          uriParams: { currency_id: currencyId }
        });

        if (response.ok || response.status === 204) {
          try {
            await Actions.callRest(context, {
              endpoint: 'oc_masters/createCustomerAudit',
              body: {
                entityType:  'Currency',
                entityId:    currencyId,
                entityName:  currLabel,
                action:      'Deleted',
                oldValue:    currRow ? 'Code: ' + currRow.currency_code + (currRow.country_name ? ' | Country: ' + currRow.country_name : '') : null,
                newValue:    null,
                performedBy: actor
              }
            });
          } catch (e) { console.warn('[audit] Failed to log currency delete:', e); }

          await Actions.fireNotificationEvent(context, {
            summary: 'Success',
            message: 'Currency deleted.',
            type: 'confirmation',
            displayMode: 'transient'
          });

          await Actions.callChain(context, { chain: 'fetchCurrenciesChain' });
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to delete currency: ' + response.statusText,
            type: 'error',
            displayMode: 'transient'
          });
        }
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to delete currency.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return deleteCurrencyChain;
});
