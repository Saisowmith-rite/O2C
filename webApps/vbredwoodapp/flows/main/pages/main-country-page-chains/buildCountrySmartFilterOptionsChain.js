/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class buildCountrySmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const items = $page.variables.allCountries || [];

      var seenNames = {};
      var countryNames = [];

      for (var i = 0; i < items.length; i++) {
        var cn = items[i].country_name;
        if (cn && !seenNames[cn]) {
          seenNames[cn] = true;
          countryNames.push({ value: cn, label: cn });
        }
      }

      countryNames.sort(function(a, b) { return a.label.localeCompare(b.label); });

      $page.variables.countryNameOptionsADP.data = countryNames;
    }
  }

  return buildCountrySmartFilterOptionsChain;
});
