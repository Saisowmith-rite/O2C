/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openEditCFChain extends ActionChain {

    async run(context, { conversionId } = {}) {
      const { $page } = context;

      if (!conversionId) return;

      var items = $page.variables.conversionFactorsADP.data || [];
      var row = items.find(function(r) { return r.conversion_id === conversionId; });
      if (!row) return;

      $page.variables.editingCFId = conversionId;
      $page.variables.newCFRecord = {
        currency_from: row.currency_from || '',
        currency_to: row.currency_to || '',
        effective_start_date: row.effective_start_date || '',
        multiplier_rate: row.multiplier_rate,
        divisor: row.divisor
      };
      document.getElementById('addCFDialog').open();
    }
  }

  return openEditCFChain;
});
