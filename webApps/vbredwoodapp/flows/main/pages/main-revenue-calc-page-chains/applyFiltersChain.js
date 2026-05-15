/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class applyFiltersChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var src  = $page.variables.allCalcs || [];
      var cust = $page.variables.filterCustomer;
      var cur  = $page.variables.filterCurrency;
      var stat = $page.variables.filterStatus;

      var out = src.filter(function (row) {
        if (cust && row.customer_name !== cust) return false;
        if (cur  && row.currency_code !== cur)  return false;
        if (stat && row.status        !== stat) return false;
        return true;
      });

      $page.variables.calcsADP.data = out;
    }
  }

  return applyFiltersChain;
});
