/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class buildUnitsSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const items = $page.variables.allUnits || [];

      var seenNames = {}, seenDates = {};
      var unitNames = [], effectiveDates = [];

      for (var i = 0; i < items.length; i++) {
        var un = items[i].unit_name;
        if (un && !seenNames[un]) {
          seenNames[un] = true;
          unitNames.push({ value: un, label: un });
        }
        var ed = items[i].effective_date;
        if (ed && !seenDates[ed]) {
          seenDates[ed] = true;
          effectiveDates.push({ value: ed, label: ed });
        }
      }

      unitNames.sort(function(a, b)      { return a.label.localeCompare(b.label); });
      effectiveDates.sort(function(a, b) { return a.label.localeCompare(b.label); });

      $page.variables.unitNameOptionsADP.data    = unitNames;
      $page.variables.effectiveDateOptionsADP.data = effectiveDates;
    }
  }

  return buildUnitsSmartFilterOptionsChain;
});
