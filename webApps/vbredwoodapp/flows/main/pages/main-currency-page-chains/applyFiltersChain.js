/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class applyFiltersChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var src     = $page.variables.allCurrencies || [];
      var country = $page.variables.filterCountry;
      var stat    = $page.variables.filterStatus;

      var out = src.filter(function (row) {
        if (country && row.country_name !== country) return false;
        if (stat && row.status !== stat) return false;
        return true;
      });

      $page.variables.currenciesADP.data = out;
    }
  }

  return applyFiltersChain;
});
