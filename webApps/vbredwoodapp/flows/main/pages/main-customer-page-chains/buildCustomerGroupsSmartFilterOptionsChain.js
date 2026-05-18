/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class buildCustomerGroupsSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const items = $page.variables.allCustomerGroups || [];

      var seenNames = {};
      var groupNames = [];

      for (var i = 0; i < items.length; i++) {
        var gn = items[i].group_name;
        if (gn && !seenNames[gn]) {
          seenNames[gn] = true;
          groupNames.push({ value: gn, label: gn });
        }
      }

      groupNames.sort(function(a, b) { return a.label.localeCompare(b.label); });

      $page.variables.groupNameOptionsADP.data = groupNames;
    }
  }

  return buildCustomerGroupsSmartFilterOptionsChain;
});
