/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainRevenueCalculationsPage {

    // Effective number of months in the project period (Start -> End).
    // Falls back to 1 so figures still show before dates are set.
    periodMonths(count) {
      return (count && count > 0) ? count : 1;
    }

    // Per-month volume x project months, formatted with thousands separators.
    aggVolume(perMonth, count) {
      var n = (count && count > 0) ? count : 1;
      return (Number(perMonth || 0) * n).toLocaleString();
    }

    // Aggregated money = per-month volume x project months x rate, as $0.00.
    aggMoney(perMonthVol, rate, count) {
      var n = (count && count > 0) ? count : 1;
      var v = Number(perMonthVol || 0) * n * Number(rate || 0);
      return '$' + v.toLocaleString(undefined, { minimumFractionDigits: 2 });
    }
  }

  return MainRevenueCalculationsPage;
});
