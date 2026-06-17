/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  const RATE = 83;
  const Q1 = new Set(['jan', 'feb', 'mar']);

  // [total, y0_3mo, y1_9mo] — monetary in INR; percentages as decimals
  const YOY = {
    headCount:           [3.96,     3.84,    4.00],
    laborRevenue:        [1965585,  473846,  1491739],
    volumeRevenue:       [0,        0,       0],
    grossRevenue:        [1965585,  473846,  1491739],
    discount:            [78623,    18954,   59670],
    netRevenue:          [1886962,  454892,  1432070],
    totalDirectCosts:    [1991983,  484496,  1507487],
    resourceCosts:       [1511983,  364496,  1147487],
    otherDirectLabor:    [180000,   45000,   135000],
    otherDirectNonLabor: [300000,   75000,   225000],
    totalOtherCosts:     [154948,   37354,   117595],
    travel:              [30240,    7290,    22950],
    contingency:         [75599,    18225,   57374],
    commission:          [18870,    4549,    14321],
    innovationFund:      [30240,    7290,    22950],
    directGrossMargin:   [-105021,  -29604,  -75417],
    directGrossMarginPct:[-5.57,    -6.51,   -5.27],
    mgmtOverheads:       [94348,    22745,   71603],
    grossMargin:         [-354317,  -89702,  -264615],
    grossMarginPct:      [-18.78,   -19.72,  -18.48],
    sgaCosts:            [320784,   77332,   243452],
    totalCosts:          [2562063,  621926,  1940137],
    operatingMargin:     [-675101,  -167033, -508067],
    operatingMarginPct:  [-35.78,   -36.72,  -35.48]
  };

  // Resource summary [total, y0_avg, y1_avg] — hours or INR rates
  const RS = {
    billedHours:       [7983.36, 1935.36, 6048.00],
    workingHours:      [7983.36, 1935.36, 6048.00],
    grossBillRate:     [246.21,  244.84,  246.65],
    netBillRate:       [236.36,  235.04,  236.78],
    totalDirectCostWH: [249.52,  250.34,  249.25],
    totalDirectCostBH: [249.52,  250.34,  249.25],
    laborCostWH:       [189.39,  188.33,  189.73],
    laborCostBH:       [189.39,  188.33,  189.73]
  };

  const PCT_KEYS  = new Set(['directGrossMarginPct', 'grossMarginPct', 'operatingMarginPct']);
  const HOUR_KEYS = new Set(['billedHours', 'workingHours']);

  class FinancialSummaryPage {

    _money(inrVal, currency) {
      const amount = currency === 'USD' ? Math.round(inrVal / RATE) : Math.round(inrVal);
      const prefix = currency === 'USD' ? '$' : '₹';
      const locale = currency === 'USD' ? 'en-US' : 'en-IN';
      return prefix + amount.toLocaleString(locale);
    }

    _fmt(key, inrVal, currency) {
      if (key === 'headCount') return (typeof inrVal === 'number' ? inrVal : parseFloat(inrVal)).toFixed(2);
      if (PCT_KEYS.has(key))   return inrVal.toFixed(2) + '%';
      return this._money(inrVal, currency);
    }

    // ── Year on Year ── period: 'total' | 'y0' | 'y1'
    yoy(key, period, currency) {
      const row = YOY[key];
      if (!row) return '—';
      const idx = period === 'total' ? 0 : period === 'y0' ? 1 : 2;
      return this._fmt(key, row[idx], currency);
    }

    // ── Month on Month ── month: 'total' | 'jan'…'dec'
    mom(key, month, currency) {
      const row = YOY[key];
      if (!row) return '—';
      const [total, y0, y1] = row;
      if (month === 'total') return this._fmt(key, total, currency);
      if (key === 'headCount') return month === 'jan' ? '3.52' : '4.00';
      if (PCT_KEYS.has(key))   return (Q1.has(month) ? y0 : y1).toFixed(2) + '%';
      const val = Q1.has(month) ? Math.round(y0 / 3) : Math.round(y1 / 9);
      return this._money(val, currency);
    }

    // ── Calendar Year ── period: 'total' | 'cy2026'
    cy(key, period, currency) {
      const row = YOY[key];
      if (!row) return '—';
      // CY 2026 spans the whole project — equals total
      return this._fmt(key, row[0], currency);
    }

    // ── Resource Summary helpers ──
    _rsVal(key, inrVal, currency) {
      if (HOUR_KEYS.has(key)) return inrVal.toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
      const rate = currency === 'USD' ? inrVal / RATE : inrVal;
      return (currency === 'USD' ? '$' : '₹') + rate.toFixed(2);
    }

    rsYoy(key, period, currency) {
      const row = RS[key];
      if (!row) return '—';
      const idx = period === 'total' ? 0 : period === 'y0' ? 1 : 2;
      return this._rsVal(key, row[idx], currency);
    }

    rsMom(key, month, currency) {
      const row = RS[key];
      if (!row) return '—';
      const [total, y0, y1] = row;
      if (month === 'total') return this._rsVal(key, total, currency);
      if (HOUR_KEYS.has(key)) {
        const val = Q1.has(month) ? y0 / 3 : y1 / 9;
        return val.toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
      }
      return this._rsVal(key, Q1.has(month) ? y0 : y1, currency);
    }

    rsCy(key, currency) {
      return this.rsYoy(key, 'total', currency);
    }

    formatCurrency(amount, currencyCode) {
      if (amount == null || amount === '') return '—';
      const code = currencyCode || 'INR';
      try {
        return new Intl.NumberFormat('en-IN', {
          style: 'currency', currency: code,
          minimumFractionDigits: 0, maximumFractionDigits: 0
        }).format(amount);
      } catch (e) {
        return amount.toLocaleString('en-IN') + ' ' + code;
      }
    }
  }

  return FinancialSummaryPage;
});
