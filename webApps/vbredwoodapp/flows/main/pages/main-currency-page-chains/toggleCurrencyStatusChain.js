/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class toggleCurrencyStatusChain extends ActionChain {

    async run(context, { currencyId, currentStatus } = {}) {
      const { $page } = context;

      if (!currencyId) return;

      var newStatus  = (currentStatus === 'Active') ? 'Inactive' : 'Active';
      var actor      = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
      var currRow    = ($page.variables.allCurrencies || []).find(function(c) { return c.currency_id === currencyId; });
      // Currencies are identified by their country on the audit page.
      var currLabel  = currRow ? (currRow.country_name || currRow.currency_code) : String(currencyId);

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_masters/patchCurrency',
          uriParams: { currency_id: currencyId },
          body: { status: newStatus }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Currency status changed to ' + newStatus + '.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        try {
          await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerAudit',
            body: {
              entityType:  'Currency',
              entityId:    currencyId,
              entityName:  currLabel,
              action:      'Status Changed',
              oldValue:    currentStatus,
              newValue:    newStatus,
              performedBy: actor
            }
          });
        } catch (e) { console.warn('[audit] Failed to log currency status toggle:', e); }

        var currencies = $page.variables.allCurrencies || [];
        var idx = currencies.findIndex(function(c) { return c.currency_id === currencyId; });
        if (idx !== -1) { currencies[idx].status = newStatus; }
        var updated = currencies.slice();
        $page.variables.allCurrencies = updated;
        $page.variables.currenciesADP.data = updated;
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to toggle currency status.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return toggleCurrencyStatusChain;
});
