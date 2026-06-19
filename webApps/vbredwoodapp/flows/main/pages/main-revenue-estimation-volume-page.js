/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainRevenueEstimationVolumePage {

    formatCurrency(amount, currencyCode) {
      if (amount == null || amount === '') return '—';
      const code = currencyCode || 'INR';
      try {
        return new Intl.NumberFormat(code === 'USD' ? 'en-US' : 'en-IN', {
          style: 'currency',
          currency: code,
          minimumFractionDigits: 0,
          maximumFractionDigits: 0
        }).format(amount);
      } catch (e) {
        return Number(amount).toLocaleString('en-IN', { minimumFractionDigits: 0 }) + ' ' + code;
      }
    }

  }

  return MainRevenueEstimationVolumePage;
});
