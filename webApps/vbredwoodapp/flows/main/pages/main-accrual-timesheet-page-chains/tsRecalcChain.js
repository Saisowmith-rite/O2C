/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class tsRecalcChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var rows = $page.variables.tsRows || [];
      var sym = $page.variables.tsCurrencySym || '';
      var total = rows.reduce(function (sum, r) {
        return sum + ((Number(r.billable) || 0) * (Number(r.rate_num) || 0));
      }, 0);
      $page.variables.tsTotalDisplay = sym + total.toLocaleString('en-US');
    }
  }

  return tsRecalcChain;
});
