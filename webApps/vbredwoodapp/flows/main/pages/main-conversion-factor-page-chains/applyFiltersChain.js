/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class applyFiltersChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var src  = $page.variables.allConversionFactors || [];
      var from = $page.variables.filterCurrencyFrom;
      var to   = $page.variables.filterCurrencyTo;
      var stat = $page.variables.filterStatus;

      var out = src.filter(function (row) {
        if (from && row.currency_from !== from) return false;
        if (to   && row.currency_to   !== to)   return false;
        if (stat && row.status        !== stat) return false;
        return true;
      });

      $page.variables.conversionFactorsADP.data = out;
    }
  }

  return applyFiltersChain;
});
