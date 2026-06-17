/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainRevenueCalcLinesPage {

    // Aggregation multiplier = number of months chosen for the line.
    // Falls back to 1 so a line with no month selected still shows base figures.
    monthCount(selectedMonths) {
      return (selectedMonths && selectedMonths.length) ? selectedMonths.length : 1;
    }

    // Per-month volume x selected-month count, formatted with thousands separators.
    aggVolume(perMonth, selectedMonths) {
      var n = (selectedMonths && selectedMonths.length) ? selectedMonths.length : 1;
      return (Number(perMonth || 0) * n).toLocaleString();
    }

    // Aggregated money = per-month volume x month count x rate, as $0.00.
    aggMoney(perMonthVol, rate, selectedMonths) {
      var n = (selectedMonths && selectedMonths.length) ? selectedMonths.length : 1;
      var v = Number(perMonthVol || 0) * n * Number(rate || 0);
      return '$' + v.toLocaleString(undefined, { minimumFractionDigits: 2 });
    }
  }

  return MainRevenueCalcLinesPage;
});
