/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['ojs/ojarraydataprovider'], (ArrayDataProvider) => {
  'use strict';

  /* Local-currency-per-USD rate resolved from oc_conversion_factor by loadFsDataChain
     via setExchangeRate(). null means no active conversion factor exists for this
     estimation's currency pair yet — cross-currency cells render '—' rather than
     guess at a rate that has nothing to do with the actual currency pair. */
  let _rate = null;
  const Q1 = new Set(['jan', 'feb', 'mar']);

  /* Static fallback — replaced at runtime by loadFsDataChain via setYoyData() */
  const STATIC_YOY = {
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

  const STATIC_RS = {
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
  const RS_KEYS   = new Set(['billedHours', 'workingHours', 'grossBillRate', 'netBillRate',
                             'totalDirectCostWH', 'totalDirectCostBH', 'laborCostWH', 'laborCostBH']);

  const MOM_PNL_ROWS = [
    { key: 'headCount',            label: 'Head Count',                   bold: false, indent: false },
    { key: 'laborRevenue',         label: 'Labor Revenue',                bold: false, indent: false },
    { key: 'volumeRevenue',        label: 'Volume Revenue',               bold: false, indent: false },
    { key: 'grossRevenue',         label: 'Gross Revenue',                bold: false, indent: false },
    { key: 'discount',             label: 'Discount',                     bold: false, indent: false },
    { key: 'netRevenue',           label: 'Net Revenue',                  bold: true,  indent: false },
    { key: 'resourceCosts',        label: 'Resource Costs',               bold: false, indent: true  },
    { key: 'otherDirectLabor',     label: 'Other Direct Costs-Labor',     bold: false, indent: true  },
    { key: 'otherDirectNonLabor',  label: 'Other Direct Costs-Non Labor', bold: false, indent: true  },
    { key: 'totalDirectCosts',     label: 'Total Direct Costs',           bold: true,  indent: false },
    { key: 'travel',               label: 'Travel',                       bold: false, indent: true  },
    { key: 'contingency',          label: 'Contingency',                  bold: false, indent: true  },
    { key: 'commission',           label: 'Commission',                   bold: false, indent: true  },
    { key: 'innovationFund',       label: 'Innovation Fund',              bold: false, indent: true  },
    { key: 'totalOtherCosts',      label: 'Total Other Costs',            bold: true,  indent: false },
    { key: 'directGrossMarginPct', label: 'Direct Gross Margin%',         bold: false, indent: false },
    { key: 'mgmtOverheads',        label: 'Management Overheads',         bold: false, indent: false },
    { key: 'directGrossMargin',    label: 'Direct Gross Margin',          bold: true,  indent: false },
    { key: 'grossMarginPct',       label: 'Gross Margin%',                bold: false, indent: false },
    { key: 'grossMargin',          label: 'Gross Margin',                 bold: true,  indent: false },
    { key: 'sgaCosts',             label: 'SG&A Costs',                   bold: false, indent: false },
    { key: 'totalCosts',           label: 'Total Costs',                  bold: true,  indent: false },
    { key: 'operatingMarginPct',   label: 'Operating Margin%',            bold: false, indent: false },
    { key: 'operatingMargin',      label: 'Operating Margin',             bold: true,  indent: false },
  ];

  const RS_ROW_DEFS = [
    { key: 'billedHours',       label: 'Billed Hours' },
    { key: 'workingHours',      label: 'Working Hours' },
    { key: 'grossBillRate',     label: 'Gross Bill Rate / Hour' },
    { key: 'netBillRate',       label: 'Net Bill Rate / Hour' },
    { key: 'totalDirectCostWH', label: 'Total Direct Cost / Working Hour' },
    { key: 'totalDirectCostBH', label: 'Total Direct Cost / Billable Hour' },
    { key: 'laborCostWH',       label: 'Labor Cost / Working Hour' },
    { key: 'laborCostBH',       label: 'Labor Cost / Billable Hour' },
  ];

  /* Module-level slots — set by loadFsDataChain after P&L is loaded */
  let _dynamicData = null;
  let _sourceCurrency = 'INR'; // currency the pnl raw values are stored in
  let _groupMonths = [3, 9];   // actual month counts per year group [y0, y1, ...]
  let _hasTransition = false;  // true when estimation has a transition period (year 0)

  class FinancialSummaryPage {

    /* Called by loadFsDataChain to inject live P&L data + source currency */
    setYoyData(data, sourceCurrency) {
      _dynamicData = data;
      _sourceCurrency = sourceCurrency || 'INR';
      _groupMonths = (data && Array.isArray(data._groupMonths) && data._groupMonths.length >= 2)
        ? data._groupMonths
        : [3, 9];
      _hasTransition = !!(data && data._hasTransition);
    }

    /* Called by loadFsDataChain with the local-currency-per-USD rate resolved from
       oc_conversion_factor for this estimation's rate card currency. Ignored (keeps
       the fallback) when no active conversion factor row exists for the pair. */
    setExchangeRate(rate) {
      if (typeof rate === 'number' && isFinite(rate) && rate > 0) _rate = rate;
    }

    _localeFor(code) {
      return code === 'INR' ? 'en-IN' : 'en-US';
    }

    /* Shared currency formatter for KPI cards and table cells — uses Intl so every
       ISO currency gets its correct symbol (£, ₹, $, …), not just the two the app
       started out supporting. */
    _fmtCurrency(amount, code, opts) {
      const locale = this._localeFor(code);
      const numOpts = Object.assign(
        { style: 'currency', currency: code, minimumFractionDigits: 0, maximumFractionDigits: 0 },
        opts || {}
      );
      try {
        return new Intl.NumberFormat(locale, numOpts).format(amount);
      } catch (e) {
        const symbol = code === 'USD' ? '$' : code === 'INR' ? '₹' : code + ' ';
        return symbol + amount.toLocaleString(locale, opts || {});
      }
    }

    hasTransition(_v) {
      return _hasTransition;
    }

    /* Actual "Mon YY – Mon YY" span for the Year 0 / Year 1 YoY column sub-headers,
       derived from the real P&L months rather than a fixed calendar year. */
    yoyYearRange(period, _v) {
      const ranges = _dynamicData && _dynamicData._yearRanges;
      return (ranges && ranges[period]) || '';
    }

    _yoyData(key) {
      if (_dynamicData && _dynamicData[key]) return _dynamicData;
      if (RS_KEYS.has(key)) return STATIC_RS;
      return STATIC_YOY;
    }

    /*
     * Convert a raw value from _sourceCurrency to displayCurrency.
     * sourceCurrency = estimation's rate card currency (what pnl rows are stored in).
     * displayCurrency = the local-currency/USD toggle the user selected.
     * Returns null (not a guessed number) when the currencies differ and no active
     * oc_conversion_factor rate has been resolved for this pair yet.
     */
    _convert(rawVal, displayCurrency) {
      const v = rawVal || 0;
      if (displayCurrency === _sourceCurrency) return Math.round(v);
      if (_rate == null) return null;
      return _sourceCurrency === 'USD' ? Math.round(v * _rate) : Math.round(v / _rate);
    }

    _money(rawVal, displayCurrency) {
      const amount = this._convert(rawVal, displayCurrency);
      return amount == null ? '—' : this._fmtCurrency(amount, displayCurrency);
    }

    _fmt(key, val, currency) {
      if (key === 'headCount') return (typeof val === 'number' ? val : parseFloat(val) || 0).toFixed(2);
      if (PCT_KEYS.has(key))   return (typeof val === 'number' ? val : 0).toFixed(2) + '%';
      return this._money(val || 0, currency);
    }

    /* _v param = $variables.pnlVersion — KO tracks it as dependency, triggers re-render on update */

    yoy(key, period, currency, _v) {
      const row = this._yoyData(key)[key];
      if (!row) return '—';
      const idx = period === 'total' ? 0 : period === 'y0' ? 1 : 2;
      return this._fmt(key, row[idx] || 0, currency);
    }

    mom(key, month, currency, _v) {
      const data = this._yoyData(key);
      const row = data[key];
      if (!row) return '—';
      const [total, y0, y1] = row;
      if (month === 'total') return this._fmt(key, total, currency);
      if (key === 'headCount') return (Q1.has(month) ? (y0 || 0) : (y1 || 0)).toFixed(2);
      if (PCT_KEYS.has(key))   return ((Q1.has(month) ? y0 : y1) || 0).toFixed(2) + '%';
      const gm = (data._groupMonths && data._groupMonths.length >= 2) ? data._groupMonths : [3, 9];
      const val = Q1.has(month) ? Math.round((y0 || 0) / (gm[0] || 3))
                                : Math.round((y1 || 0) / (gm[1] || 9));
      return this._money(val, currency);
    }

    cy(key, period, currency, _v) {
      const data = this._yoyData(key);
      if (!period || period === 'total') {
        const row = data[key];
        return row ? this._fmt(key, row[0] || 0, currency) : '—';
      }
      const year = period.replace('cy', '');
      const cyData = data._cyData;
      if (!cyData || !cyData[year]) return '—';
      const yd = cyData[year];
      if (key === 'headCount') return (yd.headCount || 0).toFixed(2);
      if (key === 'totalOtherCosts') {
        return this._money((yd.travel || 0) + (yd.contingency || 0) + (yd.commission || 0) + (yd.innovationFund || 0), currency);
      }
      if (PCT_KEYS.has(key)) {
        const nr = yd.netRevenue || 0;
        const numKey = key === 'directGrossMarginPct' ? 'directGrossMargin'
                     : key === 'grossMarginPct'       ? 'grossMargin'
                                                      : 'operatingMargin';
        return nr !== 0 ? (Math.round((yd[numKey] || 0) / nr * 10000) / 100).toFixed(2) + '%' : '0.00%';
      }
      return this._money(yd[key] || 0, currency);
    }

    _rsVal(key, val, currency) {
      if (HOUR_KEYS.has(key)) {
        return (val || 0).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
      }
      const converted = this._convert(val, currency);
      return converted == null
        ? '—'
        : this._fmtCurrency(converted, currency, { minimumFractionDigits: 2, maximumFractionDigits: 2 });
    }

    rsYoy(key, period, currency, _v) {
      const row = this._yoyData(key)[key];
      if (!row) return '—';
      const idx = period === 'total' ? 0 : period === 'y0' ? 1 : 2;
      return this._rsVal(key, row[idx] || 0, currency);
    }

    rsMom(key, month, currency, _v) {
      const row = this._yoyData(key)[key];
      if (!row) return '—';
      const [total, y0, y1] = row;
      if (month === 'total') return this._rsVal(key, total, currency);
      if (HOUR_KEYS.has(key)) {
        const val = Q1.has(month) ? (y0 || 0) / 3 : (y1 || 0) / 9;
        return val.toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
      }
      return this._rsVal(key, Q1.has(month) ? y0 : y1, currency);
    }

    rsCy(key, currency, _v) {
      return this.rsYoy(key, 'total', currency, _v);
    }

    momDyn(key, ym, currency, _v) {
      const data = this._yoyData(key);
      if (!ym || ym === 'total') {
        const row = data[key];
        return row ? this._fmt(key, row[0] || 0, currency) : '—';
      }
      const mp = data._monthlyPnl;
      if (!mp || !mp[ym]) return '—';
      const md = mp[ym];
      if (key === 'headCount') return (md.headCount || 0).toFixed(2);
      if (key === 'totalOtherCosts') {
        return this._money((md.travel || 0) + (md.contingency || 0) + (md.commission || 0) + (md.innovationFund || 0), currency);
      }
      if (PCT_KEYS.has(key)) {
        const nr = md.netRevenue || 0;
        const numKey = key === 'directGrossMarginPct' ? 'directGrossMargin'
                     : key === 'grossMarginPct'       ? 'grossMargin'
                                                      : 'operatingMargin';
        return nr !== 0 ? (Math.round((md[numKey] || 0) / nr * 10000) / 100).toFixed(2) + '%' : '0.00%';
      }
      return this._money(md[key] || 0, currency);
    }

    rsMomDyn(key, ym, currency, _v) {
      const data = this._yoyData(key);
      if (!ym || ym === 'total') {
        const row = data[key];
        return row ? this._rsVal(key, row[0] || 0, currency) : '—';
      }
      const mp = data._monthlyPnl;
      if (!mp || !mp[ym]) return '—';
      const md = mp[ym];
      if (key === 'billedHours')  return (md.billedHours  || 0).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
      if (key === 'workingHours') return (md.workingHours || 0).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
      const bh = md.billedHours || 0, wh = md.workingHours || 0;
      const rate = (num, hrs) => hrs > 0 ? Math.round(num / hrs * 100) / 100 : 0;
      let val = 0;
      if      (key === 'grossBillRate')      val = rate(md.grossRevenue     || 0, bh);
      else if (key === 'netBillRate')        val = rate(md.netRevenue       || 0, bh);
      else if (key === 'totalDirectCostWH')  val = rate(md.totalDirectCosts || 0, wh);
      else if (key === 'totalDirectCostBH')  val = rate(md.totalDirectCosts || 0, bh);
      else if (key === 'laborCostWH')        val = rate(md.resourceCosts    || 0, wh);
      else if (key === 'laborCostBH')        val = rate(md.resourceCosts    || 0, bh);
      return this._rsVal(key, val, currency);
    }

    rsCyDyn(key, year, currency, _v) {
      const data = this._yoyData(key);
      if (!year) return this.rsYoy(key, 'total', currency, _v);
      const cyData = data._cyData;
      if (!cyData || !cyData[year]) return '—';
      const yd = cyData[year];
      if (key === 'billedHours')  return (yd.billedHours  || 0).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
      if (key === 'workingHours') return (yd.workingHours || 0).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
      const bh = yd.billedHours || 0, wh = yd.workingHours || 0;
      const rate = (num, hrs) => hrs > 0 ? Math.round(num / hrs * 100) / 100 : 0;
      let val = 0;
      if      (key === 'grossBillRate')      val = rate(yd.grossRevenue     || 0, bh);
      else if (key === 'netBillRate')        val = rate(yd.netRevenue       || 0, bh);
      else if (key === 'totalDirectCostWH')  val = rate(yd.totalDirectCosts || 0, wh);
      else if (key === 'totalDirectCostBH')  val = rate(yd.totalDirectCosts || 0, bh);
      else if (key === 'laborCostWH')        val = rate(yd.resourceCosts    || 0, wh);
      else if (key === 'laborCostBH')        val = rate(yd.resourceCosts    || 0, bh);
      return this._rsVal(key, val, currency);
    }

    get pnlRowClass() {
      return function(context) {
        const d = (context && (context.row || context.rowData || context.data)) || {};
        return d._bold ? 'pnl-row-bold' : '';
      };
    }

    getMomPnlColumns(_v, yearFilter) {
      const allMonths = (_dynamicData && _dynamicData._momMonthList) || [];
      const months = (yearFilter && yearFilter !== 'all')
        ? allMonths.filter(m => m.ym.startsWith(yearFilter + '_'))
        : allMonths;
      const VAL = { sortable: 'disabled', resizable: 'disabled', headerClassName: 'pnl-val-hdr', className: 'pnl-val-cell' };
      const cols = [
        { headerText: 'Metric', field: 'metric', template: 'pnlMetricTpl', width: 220, sortable: 'disabled', resizable: 'disabled', frozenEdge: 'start' },
        { headerText: 'Total',  field: '_total',  template: 'pnlValueTpl', width: 120, frozenEdge: 'start', ...VAL },
      ];
      months.forEach(m => cols.push({ headerText: m.label, field: m.ym, template: 'pnlValueTpl', width: 100, ...VAL }));
      return cols;
    }

    getMomPnlDP(_v, currency, revenueModel, yearFilter) {
      const allMonths = (_dynamicData && _dynamicData._momMonthList) || [];
      const months = (yearFilter && yearFilter !== 'all')
        ? allMonths.filter(m => m.ym.startsWith(yearFilter + '_'))
        : allMonths;
      let rows = MOM_PNL_ROWS.map(row => {
        const obj = { _id: row.key, metric: row.label, _bold: row.bold, _indent: row.indent,
                      _total: this.momDyn(row.key, 'total', currency, _v) };
        months.forEach(m => { obj[m.ym] = this.momDyn(row.key, m.ym, currency, _v); });
        return obj;
      });
      if (revenueModel === 'Volume') rows = rows.filter(r => r._id !== 'headCount' && r._id !== 'laborRevenue');
      return new ArrayDataProvider(rows, { keyAttributes: '_id' });
    }

    getMomRsColumns(_v, yearFilter) {
      const allMonths = (_dynamicData && _dynamicData._momMonthList) || [];
      const months = (yearFilter && yearFilter !== 'all')
        ? allMonths.filter(m => m.ym.startsWith(yearFilter + '_'))
        : allMonths;
      const VAL = { sortable: 'disabled', resizable: 'disabled', headerClassName: 'pnl-val-hdr', className: 'pnl-val-cell' };
      const cols = [
        { headerText: 'Metric', field: 'metric', template: 'rsMetricTpl', width: 260, sortable: 'disabled', resizable: 'disabled', frozenEdge: 'start' },
        { headerText: 'Total',  field: '_total',  template: 'rsValueTpl', width: 130, frozenEdge: 'start', ...VAL },
      ];
      months.forEach(m => cols.push({ headerText: m.label, field: m.ym, template: 'rsValueTpl', width: 100, ...VAL }));
      return cols;
    }

    getMomRsDP(_v, currency, yearFilter) {
      const allMonths = (_dynamicData && _dynamicData._momMonthList) || [];
      const months = (yearFilter && yearFilter !== 'all')
        ? allMonths.filter(m => m.ym.startsWith(yearFilter + '_'))
        : allMonths;
      const rows = RS_ROW_DEFS.map(row => {
        const obj = { _id: row.key, metric: row.label, _bold: false,
                      _total: this.rsMomDyn(row.key, 'total', currency, _v) };
        months.forEach(m => { obj[m.ym] = this.rsMomDyn(row.key, m.ym, currency, _v); });
        return obj;
      });
      return new ArrayDataProvider(rows, { keyAttributes: '_id' });
    }

    getCyPnlColumns(_v) {
      const years = (_dynamicData && _dynamicData._cyYearList) || [];
      const VAL = { sortable: 'disabled', resizable: 'disabled', headerClassName: 'pnl-val-hdr', className: 'pnl-val-cell' };
      const cols = [
        { headerText: 'Metric', field: 'metric', template: 'pnlMetricTpl', width: 250, sortable: 'disabled', resizable: 'disabled', frozenEdge: 'start' },
        { headerText: 'Total',  field: '_total',  template: 'pnlValueTpl', width: 140, frozenEdge: 'start', ...VAL },
      ];
      years.forEach(y => cols.push({ headerText: y.label, field: y.year, template: 'pnlValueTpl', width: 140, ...VAL }));
      return cols;
    }

    getCyPnlDP(_v, currency, revenueModel) {
      const years = (_dynamicData && _dynamicData._cyYearList) || [];
      let rows = MOM_PNL_ROWS.map(row => {
        const obj = { _id: row.key, metric: row.label, _bold: row.bold, _indent: row.indent,
                      _total: this.momDyn(row.key, 'total', currency, _v) };
        years.forEach(y => { obj[y.year] = this.cy(row.key, 'cy' + y.year, currency, _v); });
        return obj;
      });
      if (revenueModel === 'Volume') rows = rows.filter(r => r._id !== 'headCount' && r._id !== 'laborRevenue');
      return new ArrayDataProvider(rows, { keyAttributes: '_id' });
    }

    getCyRsColumns(_v) {
      const years = (_dynamicData && _dynamicData._cyYearList) || [];
      const VAL = { sortable: 'disabled', resizable: 'disabled', headerClassName: 'pnl-val-hdr', className: 'pnl-val-cell' };
      const cols = [
        { headerText: 'Metric', field: 'metric', template: 'rsMetricTpl', width: 280, sortable: 'disabled', resizable: 'disabled', frozenEdge: 'start' },
        { headerText: 'Total',  field: '_total',  template: 'rsValueTpl', width: 140, frozenEdge: 'start', ...VAL },
      ];
      years.forEach(y => cols.push({ headerText: y.label, field: y.year, template: 'rsValueTpl', width: 140, ...VAL }));
      return cols;
    }

    getCyRsDP(_v, currency) {
      const years = (_dynamicData && _dynamicData._cyYearList) || [];
      const rows = RS_ROW_DEFS.map(row => {
        const obj = { _id: row.key, metric: row.label, _bold: false,
                      _total: this.rsCyDyn(row.key, null, currency, _v) };
        years.forEach(y => { obj[y.year] = this.rsCyDyn(row.key, y.year, currency, _v); });
        return obj;
      });
      return new ArrayDataProvider(rows, { keyAttributes: '_id' });
    }

    /* ================= Year-on-Year (per contract year index) ================= */

    /* P&L value for one contract year (year_index). Mirrors cy() but reads the
       _yoyGroupData buckets keyed by year_index instead of _cyData by calendar year. */
    yoyIdx(key, yidx, currency, _v) {
      const data = this._yoyData(key);
      if (yidx === 'total' || yidx == null) {
        const row = data[key];
        return row ? this._fmt(key, row[0] || 0, currency) : '—';
      }
      const gd = data._yoyGroupData;
      if (!gd || !gd[yidx]) return '—';
      const yd = gd[yidx];
      if (key === 'headCount') return (yd.headCount || 0).toFixed(2);
      if (key === 'totalOtherCosts') {
        return this._money((yd.travel || 0) + (yd.contingency || 0) + (yd.commission || 0) + (yd.innovationFund || 0), currency);
      }
      if (PCT_KEYS.has(key)) {
        const nr = yd.netRevenue || 0;
        const numKey = key === 'directGrossMarginPct' ? 'directGrossMargin'
                     : key === 'grossMarginPct'       ? 'grossMargin'
                                                      : 'operatingMargin';
        return nr !== 0 ? (Math.round((yd[numKey] || 0) / nr * 10000) / 100).toFixed(2) + '%' : '0.00%';
      }
      return this._money(yd[key] || 0, currency);
    }

    /* Resource-statistics value for one contract year. Mirrors rsCyDyn(). */
    rsYoyIdx(key, yidx, currency, _v) {
      const data = this._yoyData(key);
      if (yidx === 'total' || yidx == null) {
        const row = data[key];
        return row ? this._rsVal(key, row[0] || 0, currency) : '—';
      }
      const gd = data._yoyGroupData;
      if (!gd || !gd[yidx]) return '—';
      const yd = gd[yidx];
      if (key === 'billedHours')  return (yd.billedHours  || 0).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
      if (key === 'workingHours') return (yd.workingHours || 0).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
      const bh = yd.billedHours || 0, wh = yd.workingHours || 0;
      const rate = (num, hrs) => hrs > 0 ? Math.round(num / hrs * 100) / 100 : 0;
      let val = 0;
      if      (key === 'grossBillRate')      val = rate(yd.grossRevenue     || 0, bh);
      else if (key === 'netBillRate')        val = rate(yd.netRevenue       || 0, bh);
      else if (key === 'totalDirectCostWH')  val = rate(yd.totalDirectCosts || 0, wh);
      else if (key === 'totalDirectCostBH')  val = rate(yd.totalDirectCosts || 0, bh);
      else if (key === 'laborCostWH')        val = rate(yd.resourceCosts    || 0, wh);
      else if (key === 'laborCostBH')        val = rate(yd.resourceCosts    || 0, bh);
      return this._rsVal(key, val, currency);
    }

    getYoyPnlColumns(_v) {
      const years = (_dynamicData && _dynamicData._yoyYearList) || [];
      const VAL = { sortable: 'disabled', resizable: 'disabled', headerClassName: 'pnl-val-hdr', className: 'pnl-val-cell' };
      const cols = [
        { headerText: 'Metric', field: 'metric', template: 'pnlMetricTpl', width: 220, sortable: 'disabled', resizable: 'disabled', frozenEdge: 'start' },
        { headerText: 'Total',  field: '_total',  template: 'pnlValueTpl', width: 130, frozenEdge: 'start', ...VAL },
      ];
      years.forEach(y => cols.push({ headerText: y.label + (y.range ? ' (' + y.range + ')' : ''), field: y.field, template: 'pnlValueTpl', width: 150, ...VAL }));
      return cols;
    }

    getYoyPnlDP(_v, currency, revenueModel) {
      const years = (_dynamicData && _dynamicData._yoyYearList) || [];
      let rows = MOM_PNL_ROWS.map(row => {
        const obj = { _id: row.key, metric: row.label, _bold: row.bold, _indent: row.indent,
                      _total: this.momDyn(row.key, 'total', currency, _v) };
        years.forEach(y => { obj[y.field] = this.yoyIdx(row.key, y.yidx, currency, _v); });
        return obj;
      });
      if (revenueModel === 'Volume') rows = rows.filter(r => r._id !== 'headCount' && r._id !== 'laborRevenue');
      return new ArrayDataProvider(rows, { keyAttributes: '_id' });
    }

    getYoyRsColumns(_v) {
      const years = (_dynamicData && _dynamicData._yoyYearList) || [];
      const VAL = { sortable: 'disabled', resizable: 'disabled', headerClassName: 'pnl-val-hdr', className: 'pnl-val-cell' };
      const cols = [
        { headerText: 'Metric', field: 'metric', template: 'rsMetricTpl', width: 260, sortable: 'disabled', resizable: 'disabled', frozenEdge: 'start' },
        { headerText: 'Total',  field: '_total',  template: 'rsValueTpl', width: 140, frozenEdge: 'start', ...VAL },
      ];
      years.forEach(y => cols.push({ headerText: y.label + (y.range ? ' (' + y.range + ')' : ''), field: y.field, template: 'rsValueTpl', width: 150, ...VAL }));
      return cols;
    }

    getYoyRsDP(_v, currency) {
      const years = (_dynamicData && _dynamicData._yoyYearList) || [];
      const rows = RS_ROW_DEFS.map(row => {
        const obj = { _id: row.key, metric: row.label, _bold: false,
                      _total: this.rsYoyIdx(row.key, 'total', currency, _v) };
        years.forEach(y => { obj[y.field] = this.rsYoyIdx(row.key, y.yidx, currency, _v); });
        return obj;
      });
      return new ArrayDataProvider(rows, { keyAttributes: '_id' });
    }

    /*
     * formatCurrency — used by KPI cards.
     * amount:          raw value in sourceCurrency (estimation's rate card currency)
     * displayCurrency: what the user selected via the local-currency/USD toggle
     * sourceCurrency:  optional override; defaults to _sourceCurrency module var
     */
    formatCurrency(amount, displayCurrency, sourceCurrency) {
      if (amount == null || amount === '') return '—';
      const src = sourceCurrency || _sourceCurrency || 'INR';
      const disp = displayCurrency || src;
      if (disp === src) return this._fmtCurrency(Math.round(amount), disp);
      if (_rate == null) return '—';
      const converted = src === 'USD' ? Math.round(amount * _rate) : Math.round(amount / _rate);
      return this._fmtCurrency(converted, disp);
    }
  }

  return FinancialSummaryPage;
});
