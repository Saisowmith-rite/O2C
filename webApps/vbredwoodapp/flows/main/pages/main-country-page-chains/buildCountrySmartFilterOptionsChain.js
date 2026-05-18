/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class buildCountrySmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const items = $page.variables.allCountries || [];

      var seenNames = {};
      var seenCodes = {};
      var countryNames = [];
      var countryCodes = [];

      for (var i = 0; i < items.length; i++) {
        var cn = items[i].country_name;
        if (cn && !seenNames[cn]) {
          seenNames[cn] = true;
          countryNames.push({ value: cn, label: cn });
        }
        var cc = items[i].country_code;
        if (cc && !seenCodes[cc]) {
          seenCodes[cc] = true;
          countryCodes.push({ value: cc, label: cc });
        }
      }

      countryNames.sort(function(a, b) { return a.label.localeCompare(b.label); });
      countryCodes.sort(function(a, b) { return a.label.localeCompare(b.label); });

      $page.variables.countryNameOptionsADP.data = countryNames;
      $page.variables.countryCodeOptionsADP.data = countryCodes;
    }
  }

  return buildCountrySmartFilterOptionsChain;
});
