/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class buildUsersSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const items = $page.variables.allUsers || [];

      var seenNames = {};
      var fullNames = [];

      for (var i = 0; i < items.length; i++) {
        var fn = items[i].full_name;
        if (fn && !seenNames[fn]) {
          seenNames[fn] = true;
          fullNames.push({ value: fn, label: fn });
        }
      }

      fullNames.sort(function(a, b) { return a.label.localeCompare(b.label); });

      $page.variables.fullNameOptionsADP.data = fullNames;
    }
  }

  return buildUsersSmartFilterOptionsChain;
});
