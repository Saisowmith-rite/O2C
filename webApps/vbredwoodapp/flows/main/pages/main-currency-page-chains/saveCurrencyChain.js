/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveCurrencyChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rec = $page.variables.newCurrencyRecord;
      if (!rec.country_id || !rec.currency_code) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Please fill in all required fields.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      var editId = $page.variables.editingCurrencyId;
      var existing = ($page.variables.allCurrencies || []).filter(function(c) {
        return !editId || c.currency_id !== editId;
      });

      var countryTaken = existing.some(function(c) { return c.country_id === rec.country_id; });
      if (countryTaken) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Duplicate',
          message: 'A currency already exists for this country. Each country can only have one currency.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      var codeMatch = existing.find(function(c) {
        return (c.currency_code || '').toUpperCase() === rec.currency_code.toUpperCase();
      });
      if (codeMatch) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Duplicate',
          message: 'Currency code "' + rec.currency_code.toUpperCase() + '" is already assigned to ' + (codeMatch.country_name || 'another country') + '. Please use a different code.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      try {
        if (editId) {
          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/patchCurrency',
            uriParams: { currency_id: editId },
            body: {
              countryId: rec.country_id,
              currencyCode: rec.currency_code,
              updatedBy: 'VBCS_USER'
            }
          });
          if (!updateResp.ok) {
            var b = updateResp.body;
            throw new Error((b && (b.error || b.message)) || 'HTTP ' + updateResp.status);
          }
        } else {
          var createResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/createCurrency',
            body: {
              countryId: rec.country_id,
              currencyCode: rec.currency_code,
              createdBy: 'VBCS_USER'
            }
          });
          if (!createResp.ok) {
            var b = createResp.body;
            throw new Error((b && (b.error || b.message)) || 'HTTP ' + createResp.status);
          }
        }

        $page.variables.newCurrencyRecord = { country_id: null, currency_code: '' };
        $page.variables.editingCurrencyId = null;
        document.getElementById('addCurrencyDialog').close();

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: editId ? 'Currency updated successfully.' : 'Currency created.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'fetchCurrenciesChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to save currency.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return saveCurrencyChain;
});
