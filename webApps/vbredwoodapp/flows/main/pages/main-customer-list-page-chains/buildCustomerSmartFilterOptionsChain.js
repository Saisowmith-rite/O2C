/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class buildCustomerSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const items = $page.variables.allCustomers || [];

      var seenDates = {}, effectiveDates = [];
      var seenEndDates = {}, effectiveEndDates = [];

      for (var i = 0; i < items.length; i++) {
        var ed = items[i].effective_date;
        if (ed && !seenDates[ed]) {
          seenDates[ed] = true;
          effectiveDates.push({ value: ed, label: ed });
        }
        var eed = items[i].effective_end_date;
        if (eed && !seenEndDates[eed]) {
          seenEndDates[eed] = true;
          effectiveEndDates.push({ value: eed, label: eed });
        }
      }

      effectiveDates.sort(function(a, b) { return a.label.localeCompare(b.label); });
      effectiveEndDates.sort(function(a, b) { return a.label.localeCompare(b.label); });
      $page.variables.effectiveDateOptionsADP.data    = effectiveDates;
      $page.variables.effectiveEndDateOptionsADP.data = effectiveEndDates;
    }
  }

  return buildCustomerSmartFilterOptionsChain;
});
