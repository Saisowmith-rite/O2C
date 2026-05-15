/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class applyFiltersChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var src = $page.variables.allRateCards || [];

      var cli  = $page.variables.filterClient;
      var cur  = $page.variables.filterCurrency;
      var stat = $page.variables.filterStatus;
      var cb   = $page.variables.filterCreatedBy;
      var srch = ($page.variables.filterSearch || '').trim().toLowerCase();

      var out = src.filter(function (row) {
        if (cli  && row.client_name   !== cli)  return false;
        if (cur  && row.currency_code !== cur)  return false;
        if (stat && row.status        !== stat) return false;
        if (cb   && row.created_by    !== cb)   return false;
        if (srch) {
          var rcNum  = (row.rate_card_number || '').toLowerCase();
          var opp    = (row.opportunity_name || '').toLowerCase();
          var client = (row.client_name      || '').toLowerCase();
          if (rcNum.indexOf(srch) === -1 && opp.indexOf(srch) === -1 && client.indexOf(srch) === -1) return false;
        }
        return true;
      });

out.sort(function(a, b) {
  return (a.rate_card_number || '').localeCompare(b.rate_card_number || '', undefined, { numeric: true });
});

      $page.variables.rateCardsADP.data = out;
    }
  }

  return applyFiltersChain;
});
