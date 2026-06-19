/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainRevenueEstimationAdjustPage {

    formatCurrency(amount, currencyCode) {
      if (amount == null || amount === '') return '—';
      const code = currencyCode || 'INR';
      try {
        return new Intl.NumberFormat(code === 'USD' ? 'en-US' : 'en-IN', {
          style: 'currency', currency: code, minimumFractionDigits: 0, maximumFractionDigits: 0
        }).format(amount);
      } catch (e) {
        return Number(amount).toLocaleString('en-IN', { minimumFractionDigits: 0 }) + ' ' + code;
      }
    }

    /* Adjusted Margin % = (adjustedRevenue − totalCost) / adjustedRevenue × 100 */
    adjustedMarginPct(adjustedRevenue, totalCost) {
      var ar = Number(adjustedRevenue);
      if (!ar || isNaN(ar)) return '—';
      return ((ar - (totalCost || 0)) / ar * 100).toFixed(2) + '%';
    }

    /* Discount % = (grossRevenue − adjustedRevenue) / grossRevenue × 100 */
    discountPct(adjustedRevenue, grossRevenue) {
      var ar = Number(adjustedRevenue);
      var gr = Number(grossRevenue);
      if (!ar || isNaN(ar) || !gr) return '—';
      return ((gr - ar) / gr * 100).toFixed(2) + '%';
    }

    /* Raw discount % for the confirmation dialog text */
    discountPctRaw(adjustedRevenue, grossRevenue) {
      var ar = Number(adjustedRevenue);
      var gr = Number(grossRevenue);
      if (!ar || isNaN(ar) || !gr) return '0.00';
      return ((gr - ar) / gr * 100).toFixed(2);
    }

  }

  return MainRevenueEstimationAdjustPage;
});
