/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainRevenueEstimationDetailPage {

    formatCurrency(amount, currencyCode) {
      if (amount == null || amount === '') return '—';
      const code = currencyCode || 'USD';
      try {
        return new Intl.NumberFormat('en-US', {
          style: 'currency',
          currency: code,
          minimumFractionDigits: 0,
          maximumFractionDigits: 0
        }).format(amount);
      } catch (e) {
        return amount.toLocaleString('en-US', { minimumFractionDigits: 0 }) + ' ' + code;
      }
    }

  }

  return MainRevenueEstimationDetailPage;
});
