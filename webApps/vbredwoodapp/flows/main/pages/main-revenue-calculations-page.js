/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainRevenueCalculationsPage {

    // Number of calculation months chosen in the Period section — the
    // aggregation multiplier applied to every line. Falls back to 1.
    monthCount(calcMonth) {
      return (calcMonth && calcMonth.length) ? calcMonth.length : 1;
    }

    // Per-month volume x selected months, formatted with thousands separators.
    aggVolume(perMonth, calcMonth) {
      var n = (calcMonth && calcMonth.length) ? calcMonth.length : 1;
      return (Number(perMonth || 0) * n).toLocaleString();
    }

    // Aggregated money = per-month volume x months x rate, as $0.00.
    aggMoney(perMonthVol, rate, calcMonth) {
      var n = (calcMonth && calcMonth.length) ? calcMonth.length : 1;
      var v = Number(perMonthVol || 0) * n * Number(rate || 0);
      return '$' + v.toLocaleString(undefined, { minimumFractionDigits: 2 });
    }
  }

  return MainRevenueCalculationsPage;
});
