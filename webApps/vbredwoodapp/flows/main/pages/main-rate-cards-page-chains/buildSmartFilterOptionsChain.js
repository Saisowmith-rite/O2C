/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class buildSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const items = $page.variables.allRateCards || [];

      var seenRCNumbers     = {};
      var seenOpportunities = {};
      var rcNumbers     = [];
      var opportunities = [];

      for (var i = 0; i < items.length; i++) {
        var rn = items[i].rate_card_number;
        if (rn && !seenRCNumbers[rn]) {
          seenRCNumbers[rn] = true;
          rcNumbers.push({ value: rn, label: rn });
        }
        var op = items[i].opportunity_name;
        if (op && !seenOpportunities[op]) {
          seenOpportunities[op] = true;
          opportunities.push({ value: op, label: op });
        }
      }

      rcNumbers.sort(function(a, b)     { return a.label.localeCompare(b.label); });
      opportunities.sort(function(a, b) { return a.label.localeCompare(b.label); });

      $page.variables.rcNumberOptionsADP.data    = rcNumbers;
      $page.variables.opportunityOptionsADP.data = opportunities;
    }
  }

  return buildSmartFilterOptionsChain;
});
