/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openEditCurrencyChain extends ActionChain {

    async run(context, { currencyId } = {}) {
      const { $page } = context;

      if (!currencyId) return;

      var currencies = $page.variables.currenciesADP.data || [];
      var row = currencies.find(function(c) { return c.currency_id === currencyId; });
      if (!row) return;

      $page.variables.editingCurrencyId = currencyId;
      $page.variables.newCurrencyRecord = {
        country_id: row.country_id,
        currency_code: row.currency_code || ''
      };
      document.getElementById('addCurrencyDialog').open();
    }
  }

  return openEditCurrencyChain;
});
