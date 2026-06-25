/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class buildItemGroupingSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const items = $page.variables.allGroupings || [];

      var seenNames = {}, seenDates = {};
      var groupingNames = [], effectiveDates = [];

      for (var i = 0; i < items.length; i++) {
        var gn = items[i].grouping_name;
        if (gn && !seenNames[gn]) {
          seenNames[gn] = true;
          groupingNames.push({ value: gn, label: gn });
        }
        var ed = items[i].effective_date;
        if (ed && !seenDates[ed]) {
          seenDates[ed] = true;
          effectiveDates.push({ value: ed, label: ed });
        }
      }

      groupingNames.sort(function(a, b)  { return a.label.localeCompare(b.label); });
      effectiveDates.sort(function(a, b) { return a.label.localeCompare(b.label); });

      $page.variables.groupingNameOptionsADP.data  = groupingNames;
      $page.variables.effectiveDateOptionsADP.data = effectiveDates;
    }
  }

  return buildItemGroupingSmartFilterOptionsChain;
});
