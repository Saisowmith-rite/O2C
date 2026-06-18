/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['ojs/ojconfig'], (ojConfig) => {
  'use strict';

  /*
   * JET's default oj-bind-html sanitizer strips <table>/<tr>/<td> and all style= attributes.
   * Register a passthrough factory so our trusted, internally-generated table HTML renders.
   * Safe here because all HTML bound via getMom/getCy functions comes from page code, not user input.
   */
  try {
    ojConfig.setSanitizerFactory({
      createSanitizer: function () {
        return { sanitize: function (html) { return html; } };
      }
    });
  } catch (e) {
    /* setSanitizerFactory not available in this JET build — oj-bind-html will use its default */
    console.warn('[FinancialSummary] Could not set sanitizer factory:', e && e.message);
  }

  const RATE = 83;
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
    { key: 'headCount',           label: 'Head Count',                   bold: false, indent: false },
    { key: 'laborRevenue',        label: 'Labor Revenue',                bold: false, indent: false },
    { key: 'volumeRevenue',       label: 'Volume Revenue',               bold: false, indent: false },
    { key: 'grossRevenue',        label: 'Gross Revenue',                bold: false, indent: false },
    { key: 'discount',            label: 'Discount',                     bold: false, indent: false },
    { key: 'netRevenue',          label: 'Net Revenue',                  bold: true,  indent: false },
    { key: 'totalDirectCosts',    label: 'Total Direct Costs',           bold: true,  indent: false },
    { key: 'resourceCosts',       label: 'Resource Costs',               bold: false, indent: true  },
    { key: 'otherDirectLabor',    label: 'Other Direct Costs-Labor',     bold: false, indent: true  },
    { key: 'otherDirectNonLabor', label: 'Other Direct Costs-Non Labor', bold: false, indent: true  },
    { key: 'totalOtherCosts',     label: 'Total Other Costs',            bold: true,  indent: false },
    { key: 'travel',              label: 'Travel',                       bold: false, indent: true  },
    { key: 'contingency',         label: 'Contingency',                  bold: false, indent: true  },
    { key: 'commission',          label: 'Commission',                   bold: false, indent: true  },
    { key: 'innovationFund',      label: 'Innovation Fund',              bold: false, indent: true  },
    { key: 'directGrossMargin',   label: 'Direct Gross Margin',          bold: true,  indent: false },
    { key: 'directGrossMarginPct',label: 'Direct Gross Margin%',         bold: false, indent: false },
    { key: 'mgmtOverheads',       label: 'Management Overheads',         bold: false, indent: false },
    { key: 'grossMargin',         label: 'Gross Margin',                 bold: true,  indent: false },
    { key: 'grossMarginPct',      label: 'Gross Margin%',                bold: false, indent: false },
    { key: 'sgaCosts',            label: 'SG&amp;A Costs',               bold: false, indent: false },
    { key: 'totalCosts',          label: 'Total Costs',                  bold: true,  indent: false },
    { key: 'operatingMargin',     label: 'Operating Margin',             bold: true,  indent: false },
    { key: 'operatingMarginPct',  label: 'Operating Margin%',            bold: false, indent: false },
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

  class FinancialSummaryPage {

    /* Called by loadFsDataChain to inject live P&L data + source currency */
    setYoyData(data, sourceCurrency) {
      _dynamicData = data;
      _sourceCurrency = sourceCurrency || 'INR';
      _groupMonths = (data && Array.isArray(data._groupMonths) && data._groupMonths.length >= 2)
        ? data._groupMonths
        : [3, 9];
    }

    _yoyData(key) {
      if (_dynamicData && _dynamicData[key]) return _dynamicData;
      if (RS_KEYS.has(key)) return STATIC_RS;
      return STATIC_YOY;
    }

    /*
     * Convert a raw value from _sourceCurrency to displayCurrency.
     * sourceCurrency = estimation's rate card currency (what pnl rows are stored in).
     * displayCurrency = the INR/USD toggle the user selected.
     */
    _convert(rawVal, displayCurrency) {
      const v = rawVal || 0;
      if (_sourceCurrency === 'USD' && displayCurrency === 'INR') return Math.round(v * RATE);
      if (_sourceCurrency === 'INR' && displayCurrency === 'USD') return Math.round(v / RATE);
      return Math.round(v); // same currency — no conversion
    }

    _money(rawVal, displayCurrency) {
      const amount = this._convert(rawVal, displayCurrency);
      const prefix = displayCurrency === 'USD' ? '$' : '₹';
      const locale = displayCurrency === 'USD' ? 'en-US' : 'en-IN';
      return prefix + amount.toLocaleString(locale);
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
      // period = 'cy2026', 'cy2027', etc.
      const year = period.replace('cy', '');
      const cyData = data._cyData;
      if (!cyData || !cyData[year]) return '—';
      const yd = cyData[year];
      if (key === 'headCount') return (yd.headCount || 0).toFixed(2);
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
      const prefix = currency === 'USD' ? '$' : '₹';
      const locale = currency === 'USD' ? 'en-US' : 'en-IN';
      return prefix + converted.toLocaleString(locale, { minimumFractionDigits: 2, maximumFractionDigits: 2 });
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

    /* momDyn — actual per-month value from _monthlyPnl lookup */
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
      if (PCT_KEYS.has(key)) {
        const nr = md.netRevenue || 0;
        const numKey = key === 'directGrossMarginPct' ? 'directGrossMargin'
                     : key === 'grossMarginPct'       ? 'grossMargin'
                                                      : 'operatingMargin';
        return nr !== 0 ? (Math.round((md[numKey] || 0) / nr * 10000) / 100).toFixed(2) + '%' : '0.00%';
      }
      return this._money(md[key] || 0, currency);
    }

    /* rsMomDyn — actual per-month RS metrics from _monthlyPnl */
    rsMomDyn(key, ym, currency, _v) {
      const data = this._yoyData(key);
      if (!ym || ym === 'total') {
        const row = data[key];
        return row ? this._rsVal(key, row[0] || 0, currency) : '—';
      }
      const mp = data._monthlyPnl;
      if (!mp || !mp[ym]) return '—';
      const md = mp[ym];
      if (key === 'billedHours') {
        return (md.billedHours || 0).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
      }
      if (key === 'workingHours') {
        return (md.workingHours || 0).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
      }
      const bh = md.billedHours || 0, wh = md.workingHours || 0;
      const rate = (num, hrs) => hrs > 0 ? Math.round(num / hrs * 100) / 100 : 0;
      let val = 0;
      if      (key === 'grossBillRate')      val = rate(md.grossRevenue    || 0, bh);
      else if (key === 'netBillRate')        val = rate(md.netRevenue      || 0, bh);
      else if (key === 'totalDirectCostWH')  val = rate(md.totalDirectCosts|| 0, wh);
      else if (key === 'totalDirectCostBH')  val = rate(md.totalDirectCosts|| 0, bh);
      else if (key === 'laborCostWH')        val = rate(md.resourceCosts   || 0, wh);
      else if (key === 'laborCostBH')        val = rate(md.resourceCosts   || 0, bh);
      return this._rsVal(key, val, currency);
    }

    /* rsCyDyn — per-calendar-year RS metrics aggregated in _cyData */
    rsCyDyn(key, year, currency, _v) {
      const data = this._yoyData(key);
      if (!year) return this.rsYoy(key, 'total', currency, _v);
      const cyData = data._cyData;
      if (!cyData || !cyData[year]) return '—';
      const yd = cyData[year];
      if (key === 'billedHours') {
        return (yd.billedHours || 0).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
      }
      if (key === 'workingHours') {
        return (yd.workingHours || 0).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
      }
      const bh = yd.billedHours || 0, wh = yd.workingHours || 0;
      const rate = (num, hrs) => hrs > 0 ? Math.round(num / hrs * 100) / 100 : 0;
      let val = 0;
      if      (key === 'grossBillRate')      val = rate(yd.grossRevenue    || 0, bh);
      else if (key === 'netBillRate')        val = rate(yd.netRevenue      || 0, bh);
      else if (key === 'totalDirectCostWH')  val = rate(yd.totalDirectCosts|| 0, wh);
      else if (key === 'totalDirectCostBH')  val = rate(yd.totalDirectCosts|| 0, bh);
      else if (key === 'laborCostWH')        val = rate(yd.resourceCosts   || 0, wh);
      else if (key === 'laborCostBH')        val = rate(yd.resourceCosts   || 0, bh);
      return this._rsVal(key, val, currency);
    }

    getMomPnlHtml(currency, _v) {
      const months = (_dynamicData && _dynamicData._momMonthList) || [];
      const TH  = 'padding:10px 8px;text-align:right;font-size:11px;font-weight:700;color:#64748B;text-transform:uppercase;letter-spacing:0.5px;white-space:nowrap;min-width:60px;';
      const TH0 = 'padding:10px 16px;text-align:left;font-size:11px;font-weight:700;color:#64748B;text-transform:uppercase;letter-spacing:0.5px;min-width:200px;';
      const THT = 'padding:10px 10px;text-align:right;font-size:11px;font-weight:700;color:#64748B;text-transform:uppercase;letter-spacing:0.5px;white-space:nowrap;';
      let h = '<table style="width:100%;border-collapse:collapse;font-size:12px;">';
      h += '<thead><tr style="background:#F8F7F6;border-bottom:2px solid #E5E3E0;">';
      h += '<th style="' + TH0 + '">Metric</th><th style="' + THT + '">Total</th>';
      months.forEach(m => { h += '<th style="' + TH + '">' + m.label + '</th>'; });
      h += '</tr></thead><tbody>';
      MOM_PNL_ROWS.forEach((row, idx) => {
        const last = idx === MOM_PNL_ROWS.length - 1;
        const trS  = row.bold ? 'border-bottom:2px solid #E5E3E0;background:#FAFAFA;' : last ? '' : 'border-bottom:1px solid #F1F5F9;';
        const lp   = row.indent ? 'padding:9px 16px 9px 28px;' : 'padding:9px 16px;';
        const tdL  = row.bold ? lp + 'font-weight:700;color:#1E293B;' : lp + 'color:#374151;';
        const tdV  = row.bold ? 'padding:9px 10px;text-align:right;font-weight:700;color:#1E293B;' : 'padding:9px 10px;text-align:right;color:#1E293B;';
        h += '<tr style="' + trS + '"><td style="' + tdL + '">' + row.label + '</td>';
        h += '<td style="' + tdV + '">' + this.momDyn(row.key, 'total', currency, _v) + '</td>';
        months.forEach(m => { h += '<td style="padding:9px 8px;text-align:right;color:#1E293B;">' + this.momDyn(row.key, m.ym, currency, _v) + '</td>'; });
        h += '</tr>';
      });
      h += '</tbody></table>';
      return h;
    }

    getMomRsHtml(currency, _v) {
      const months = (_dynamicData && _dynamicData._momMonthList) || [];
      const TH  = 'padding:10px 8px;text-align:right;font-size:11px;font-weight:700;color:#64748B;text-transform:uppercase;letter-spacing:0.5px;white-space:nowrap;min-width:60px;';
      const TH0 = 'padding:10px 16px;text-align:left;font-size:11px;font-weight:700;color:#64748B;text-transform:uppercase;letter-spacing:0.5px;min-width:200px;';
      const THT = 'padding:10px 10px;text-align:right;font-size:11px;font-weight:700;color:#64748B;text-transform:uppercase;letter-spacing:0.5px;white-space:nowrap;';
      let h = '<table style="width:100%;border-collapse:collapse;font-size:12px;">';
      h += '<thead><tr style="background:#F8F7F6;border-bottom:2px solid #E5E3E0;">';
      h += '<th style="' + TH0 + '">Metric</th><th style="' + THT + '">Total</th>';
      months.forEach(m => { h += '<th style="' + TH + '">' + m.label + '</th>'; });
      h += '</tr></thead><tbody>';
      RS_ROW_DEFS.forEach((row, idx) => {
        const last = idx === RS_ROW_DEFS.length - 1;
        const trS  = last ? '' : 'border-bottom:1px solid #F1F5F9;';
        h += '<tr style="' + trS + '"><td style="padding:9px 16px;color:#374151;">' + row.label + '</td>';
        h += '<td style="padding:9px 10px;text-align:right;font-weight:600;color:#1E293B;">' + this.rsMomDyn(row.key, 'total', currency, _v) + '</td>';
        months.forEach(m => { h += '<td style="padding:9px 8px;text-align:right;color:#1E293B;">' + this.rsMomDyn(row.key, m.ym, currency, _v) + '</td>'; });
        h += '</tr>';
      });
      h += '</tbody></table>';
      return h;
    }

    getCyPnlHtml(currency, _v) {
      const years = (_dynamicData && _dynamicData._cyYearList) || [];
      const TH  = 'padding:10px 16px;text-align:right;font-size:11px;font-weight:700;color:#64748B;text-transform:uppercase;letter-spacing:0.5px;white-space:nowrap;';
      const TH0 = 'padding:10px 16px;text-align:left;font-size:11px;font-weight:700;color:#64748B;text-transform:uppercase;letter-spacing:0.5px;min-width:220px;';
      let h = '<table style="width:100%;border-collapse:collapse;font-size:13px;">';
      h += '<thead><tr style="background:#F8F7F6;border-bottom:2px solid #E5E3E0;">';
      h += '<th style="' + TH0 + '">Metric</th><th style="' + TH + '">Total</th>';
      years.forEach(y => { h += '<th style="' + TH + '">' + y.label + '</th>'; });
      h += '</tr></thead><tbody>';
      MOM_PNL_ROWS.forEach((row, idx) => {
        const last = idx === MOM_PNL_ROWS.length - 1;
        const trS  = row.bold ? 'border-bottom:2px solid #E5E3E0;background:#FAFAFA;' : last ? '' : 'border-bottom:1px solid #F1F5F9;';
        const lp   = row.indent ? 'padding:9px 16px 9px 28px;' : 'padding:9px 16px;';
        const tdL  = row.bold ? lp + 'font-weight:700;color:#1E293B;' : lp + 'color:#374151;';
        const tdV  = row.bold ? 'padding:9px 16px;text-align:right;font-weight:700;color:#1E293B;' : 'padding:9px 16px;text-align:right;color:#1E293B;';
        h += '<tr style="' + trS + '"><td style="' + tdL + '">' + row.label + '</td>';
        h += '<td style="' + tdV + '">' + this.cy(row.key, 'total', currency, _v) + '</td>';
        years.forEach(y => { h += '<td style="' + tdV + '">' + this.cy(row.key, 'cy' + y.year, currency, _v) + '</td>'; });
        h += '</tr>';
      });
      h += '</tbody></table>';
      return h;
    }

    getCyRsHtml(currency, _v) {
      const years = (_dynamicData && _dynamicData._cyYearList) || [];
      const TH  = 'padding:10px 16px;text-align:right;font-size:11px;font-weight:700;color:#64748B;text-transform:uppercase;letter-spacing:0.5px;white-space:nowrap;';
      const TH0 = 'padding:10px 16px;text-align:left;font-size:11px;font-weight:700;color:#64748B;text-transform:uppercase;letter-spacing:0.5px;min-width:220px;';
      let h = '<table style="width:100%;border-collapse:collapse;font-size:13px;">';
      h += '<thead><tr style="background:#F8F7F6;border-bottom:2px solid #E5E3E0;">';
      h += '<th style="' + TH0 + '">Metric</th><th style="' + TH + '">Total</th>';
      years.forEach(y => { h += '<th style="' + TH + '">' + y.label + '</th>'; });
      h += '</tr></thead><tbody>';
      RS_ROW_DEFS.forEach((row, idx) => {
        const last = idx === RS_ROW_DEFS.length - 1;
        const trS  = last ? '' : 'border-bottom:1px solid #F1F5F9;';
        h += '<tr style="' + trS + '"><td style="padding:9px 16px;color:#374151;">' + row.label + '</td>';
        h += '<td style="padding:9px 16px;text-align:right;font-weight:600;color:#1E293B;">' + this.rsCyDyn(row.key, null, currency, _v) + '</td>';
        years.forEach(y => { h += '<td style="padding:9px 16px;text-align:right;color:#1E293B;">' + this.rsCyDyn(row.key, y.year, currency, _v) + '</td>'; });
        h += '</tr>';
      });
      h += '</tbody></table>';
      return h;
    }

    /*
     * formatCurrency — used by KPI cards.
     * amount:          raw value in sourceCurrency (estimation's rate card currency)
     * displayCurrency: what the user selected via the INR/USD toggle
     * sourceCurrency:  optional override; defaults to _sourceCurrency module var
     */
    formatCurrency(amount, displayCurrency, sourceCurrency) {
      if (amount == null || amount === '') return '—';
      const src = sourceCurrency || _sourceCurrency || 'INR';
      const disp = displayCurrency || 'INR';
      let converted = amount;
      if (src === 'USD' && disp === 'INR')      converted = Math.round(amount * RATE);
      else if (src === 'INR' && disp === 'USD') converted = Math.round(amount / RATE);
      else                                       converted = Math.round(amount);
      const code   = disp === 'USD' ? 'USD' : 'INR';
      const locale = disp === 'USD' ? 'en-US' : 'en-IN';
      try {
        return new Intl.NumberFormat(locale, {
          style: 'currency', currency: code,
          minimumFractionDigits: 0, maximumFractionDigits: 0
        }).format(converted);
      } catch (e) {
        return (disp === 'USD' ? '$' : '₹') + converted.toLocaleString(locale);
      }
    }
  }

  return FinancialSummaryPage;
});
