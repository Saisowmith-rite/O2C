/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainRevenueEstimationFinancialSummaryPage {

    formatCurrency(amount, currencyCode) {
      if (amount == null || amount === '') return '—';
      const code = currencyCode || 'INR';
      try {
        return new Intl.NumberFormat('en-IN', {
          style: 'currency',
          currency: code,
          minimumFractionDigits: 0,
          maximumFractionDigits: 0
        }).format(amount);
      } catch (e) {
        return amount.toLocaleString('en-IN', { minimumFractionDigits: 0 }) + ' ' + code;
      }
    }

  }

  return MainRevenueEstimationFinancialSummaryPage;
});
