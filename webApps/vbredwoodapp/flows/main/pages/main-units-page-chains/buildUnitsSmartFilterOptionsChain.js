/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class buildUnitsSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const items = $page.variables.allUnits || [];

      var seenNames = {};
      var unitNames = [];

      for (var i = 0; i < items.length; i++) {
        var un = items[i].unit_name;
        if (un && !seenNames[un]) {
          seenNames[un] = true;
          unitNames.push({ value: un, label: un });
        }
      }

      unitNames.sort(function(a, b) { return a.label.localeCompare(b.label); });

      $page.variables.unitNameOptionsADP.data = unitNames;
    }
  }

  return buildUnitsSmartFilterOptionsChain;
});
