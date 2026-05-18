/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class buildCustomerSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const items = $page.variables.allCustomers || [];

      var seenDates = {};
      var effectiveDates = [];

      for (var i = 0; i < items.length; i++) {
        var ed = items[i].effective_date;
        if (ed && !seenDates[ed]) {
          seenDates[ed] = true;
          effectiveDates.push({ value: ed, label: ed });
        }
      }

      effectiveDates.sort(function(a, b) { return a.label.localeCompare(b.label); });

      $page.variables.effectiveDateOptionsADP.data = effectiveDates;
    }
  }

  return buildCustomerSmartFilterOptionsChain;
});
