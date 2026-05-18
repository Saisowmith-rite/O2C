/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class buildCurrencySmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const items = $page.variables.allCurrencies || [];

      var seenCodes = {};
      var currencyCodes = [];

      for (var i = 0; i < items.length; i++) {
        var cc = items[i].currency_code;
        if (cc && !seenCodes[cc]) {
          seenCodes[cc] = true;
          currencyCodes.push({ value: cc, label: cc });
        }
      }

      currencyCodes.sort(function(a, b) { return a.label.localeCompare(b.label); });

      $page.variables.currencyCodeOptionsADP.data = currencyCodes;
    }
  }

  return buildCurrencySmartFilterOptionsChain;
});
