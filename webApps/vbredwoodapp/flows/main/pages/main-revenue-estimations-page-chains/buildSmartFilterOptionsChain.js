/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class buildSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const items = $page.variables.allEstimations || [];

      var seenNumbers = {}, seenOpportunities = {}, seenContracts = {}, seenProjects = {};
      var numbers = [], opportunities = [], contracts = [], projects = [];

      for (var i = 0; i < items.length; i++) {
        var en = items[i].estimation_number;
        if (en && !seenNumbers[en]) { seenNumbers[en] = true; numbers.push({ value: en, label: en }); }

        var op = items[i].opportunity_name;
        if (op && !seenOpportunities[op]) { seenOpportunities[op] = true; opportunities.push({ value: op, label: op }); }

        var cn = items[i].contract_number;
        if (cn && !seenContracts[cn]) { seenContracts[cn] = true; contracts.push({ value: cn, label: cn }); }

        var pn = items[i].project_number;
        if (pn && !seenProjects[pn]) { seenProjects[pn] = true; projects.push({ value: pn, label: pn }); }
      }

      numbers.sort(function(a, b)       { return a.label.localeCompare(b.label); });
      opportunities.sort(function(a, b) { return a.label.localeCompare(b.label); });
      contracts.sort(function(a, b)     { return a.label.localeCompare(b.label); });
      projects.sort(function(a, b)      { return a.label.localeCompare(b.label); });

      $page.variables.estimationNumberOptionsADP.data  = numbers;
      $page.variables.opportunityOptionsADP.data       = opportunities;
      $page.variables.contractNumberOptionsADP.data    = contracts;
      $page.variables.projectNumberOptionsADP.data     = projects;
    }
  }

  return buildSmartFilterOptionsChain;
});
