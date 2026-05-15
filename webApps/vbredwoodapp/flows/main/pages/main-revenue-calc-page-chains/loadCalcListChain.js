/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadCalcListChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_revenuecalc/listRevenueCalcs'
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var items = response.body.items || [];

        items.sort(function(a, b) {
          return (b.created_on || '').localeCompare(a.created_on || '');
        });

        $page.variables.allCalcs = items;

        var seenCust = {}, seenCur = {}, seenStat = {};
        var custs = [], curs = [], stats = [];
        for (var i = 0; i < items.length; i++) {
          var cn = items[i].customer_name;
          if (cn && !seenCust[cn]) { seenCust[cn] = true; custs.push({ value: cn, label: cn }); }
          var cc = items[i].currency_code;
          if (cc && !seenCur[cc]) { seenCur[cc] = true; curs.push({ value: cc, label: cc }); }
          var st = items[i].status;
          if (st && !seenStat[st]) { seenStat[st] = true; stats.push({ value: st, label: st }); }
        }
        custs.sort(function(a, b) { return a.label.localeCompare(b.label); });
        curs.sort(function(a, b)  { return a.label.localeCompare(b.label); });
        stats.sort(function(a, b) { return a.label.localeCompare(b.label); });

        $page.variables.customerOptionsADP.data = custs;
        $page.variables.currencyOptionsADP.data = curs;
        $page.variables.statusOptionsADP.data   = stats;

        await Actions.callChain(context, { chain: 'applyFiltersChain' });
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load calculations.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadCalcListChain;
});
