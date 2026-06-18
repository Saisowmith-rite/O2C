/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainRevenueCalculationsPage {

    // Number of months to calculate revenue over:
    //  - if specific Calculation Month(s) are selected, use that count
    //  - otherwise use the full project period (all months between dates)
    //  - fallback 1 so figures still show before dates are set
    calcMonths(calcMonth, periodMonthCount) {
      if (calcMonth && calcMonth.length > 0) {
        return calcMonth.length;
      }
      return (periodMonthCount && periodMonthCount > 0) ? periodMonthCount : 1;
    }

    // Aggregated money = per-month volume x months x rate, formatted as $0.00.
    aggMoney(perMonthVol, rate, months) {
      var n = (months && months > 0) ? months : 1;
      var v = Number(perMonthVol || 0) * n * Number(rate || 0);
      return '$' + v.toLocaleString(undefined, { minimumFractionDigits: 2 });
    }
  }

  return MainRevenueCalculationsPage;
});
