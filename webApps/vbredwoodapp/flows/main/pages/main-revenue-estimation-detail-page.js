/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['ojs/ojcontext'], (Context) => {
  'use strict';

  class MainRevenueEstimationDetailPage {

    /* Validate all editable fields inside an oj-validation-group; show inline messages if invalid. */
    checkValidationGroup(trackerId) {
      const tracker = document.getElementById(trackerId);
      if (!tracker) return true;
      if (tracker.valid === 'valid') return true;
      tracker.showMessages();
      tracker.focusOn('@firstInvalidShown');
      return false;
    }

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
