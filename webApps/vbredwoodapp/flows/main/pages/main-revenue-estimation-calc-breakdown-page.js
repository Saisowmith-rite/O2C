/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class PageModule {

    formatCurrency(value, currencyCode) {
      var code = currencyCode || 'INR';
      var locale = code === 'USD' ? 'en-US' : 'en-IN';
      try {
        return new Intl.NumberFormat(locale, {
          style: 'currency', currency: code,
          minimumFractionDigits: 0, maximumFractionDigits: 0
        }).format(value || 0);
      } catch (e) {
        return (value || 0).toFixed(0);
      }
    }

    formatNum(value) {
      if (value === '—' || value == null) return '—';
      var n = Number(value);
      if (isNaN(n)) return value;
      return new Intl.NumberFormat('en-IN', { minimumFractionDigits: 0, maximumFractionDigits: 2 }).format(n);
    }

    zoneColor(zone) {
      if (zone === 'ARC')  return 'color:#16A34A; font-weight:700;';
      if (zone === 'RRC')  return 'color:#DC2626; font-weight:700;';
      if (zone === 'Within Band') return 'color:#2563EB; font-weight:600;';
      return 'color:#64748B;';
    }
  }

  return PageModule;
});
