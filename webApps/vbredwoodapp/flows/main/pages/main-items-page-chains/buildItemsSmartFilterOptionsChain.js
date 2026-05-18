/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class buildItemsSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const items = $page.variables.allItems || [];

      var seenNames = {}, seenDates = {};
      var itemNames = [], effectiveDates = [];

      for (var i = 0; i < items.length; i++) {
        var nm = items[i].item_name;
        if (nm && !seenNames[nm]) {
          seenNames[nm] = true;
          itemNames.push({ value: nm, label: nm });
        }
        var ed = items[i].effective_date;
        if (ed && !seenDates[ed]) {
          seenDates[ed] = true;
          effectiveDates.push({ value: ed, label: ed });
        }
      }

      itemNames.sort(function(a, b)      { return a.label.localeCompare(b.label); });
      effectiveDates.sort(function(a, b) { return a.label.localeCompare(b.label); });

      $page.variables.itemNameOptionsADP.data      = itemNames;
      $page.variables.effectiveDateOptionsADP.data = effectiveDates;
    }
  }

  return buildItemsSmartFilterOptionsChain;
});
