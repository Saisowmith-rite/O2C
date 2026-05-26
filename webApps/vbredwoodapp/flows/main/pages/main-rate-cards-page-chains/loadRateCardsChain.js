/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadRateCardsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/listAllRateCards'
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var items = response.body.items || [];

        $page.variables.allRateCards = items;
        $page.variables.rateCardsADP.data = items;

        var seenClients    = {};
        var seenCurrencies = {};
        var seenCreatedBy  = {};
        var seenVersions   = {};
        var clients    = [];
        var currencies = [];
        var createdBys = [];
        var versions   = [];

        for (var i = 0; i < items.length; i++) {
          var cn = items[i].client_name;
          if (cn && !seenClients[cn])    { seenClients[cn] = true;    clients.push({ value: cn, label: cn }); }
          var cc = items[i].currency_code;
          if (cc && !seenCurrencies[cc]) { seenCurrencies[cc] = true; currencies.push({ value: cc, label: cc }); }
          var cb = items[i].created_by;
          if (cb && !seenCreatedBy[cb])  { seenCreatedBy[cb] = true;  createdBys.push({ value: cb, label: cb }); }
          var vn = items[i].version_no;
          if (vn && !seenVersions[vn])   { seenVersions[vn] = true;   versions.push({ value: vn, label: 'v' + vn }); }
        }

        clients.sort(function(a, b)    { return a.label.localeCompare(b.label); });
        currencies.sort(function(a, b) { return a.label.localeCompare(b.label); });
        createdBys.sort(function(a, b) { return a.label.localeCompare(b.label); });
        versions.sort(function(a, b)   { return a.label.localeCompare(b.label); });

        $page.variables.clientOptionsADP.data    = clients;
        $page.variables.currencyOptionsADP.data  = currencies;
        $page.variables.createdByOptionsADP.data = createdBys;
        $page.variables.versionOptionsADP.data   = versions;

      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load rate cards.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadRateCardsChain;
});
