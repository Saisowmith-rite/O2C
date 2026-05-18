/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class buildCFSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const items = $page.variables.allConversionFactors || [];

      var seenDates = {}, seenRates = {}, seenDivisors = {};
      var effectiveDates = [], multiplierRates = [], divisors = [];

      for (var i = 0; i < items.length; i++) {
        var ed = items[i].effective_start_date;
        if (ed && !seenDates[ed]) {
          seenDates[ed] = true;
          effectiveDates.push({ value: ed, label: ed });
        }
        var mr = items[i].multiplier_rate;
        if (mr != null && !seenRates[mr]) {
          seenRates[mr] = true;
          multiplierRates.push({ value: String(mr), label: String(mr) });
        }
        var dv = items[i].divisor;
        if (dv != null && !seenDivisors[dv]) {
          seenDivisors[dv] = true;
          divisors.push({ value: String(dv), label: String(dv) });
        }
      }

      effectiveDates.sort(function(a, b) { return a.label.localeCompare(b.label); });
      multiplierRates.sort(function(a, b) { return parseFloat(a.label) - parseFloat(b.label); });
      divisors.sort(function(a, b)        { return parseFloat(a.label) - parseFloat(b.label); });

      $page.variables.effectiveDateOptionsADP.data  = effectiveDates;
      $page.variables.multiplierRateOptionsADP.data = multiplierRates;
      $page.variables.divisorOptionsADP.data        = divisors;
    }
  }

  return buildCFSmartFilterOptionsChain;
});
