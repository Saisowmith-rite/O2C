/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['ojs/ojarraydataprovider', 'ojs/ojcontext'], (ArrayDataProvider, Context) => {
  'use strict';

  /* Right-aligned value/header styling — reuse the shared P&L table helpers */
  const VAL = { sortable: 'disabled', resizable: 'disabled', headerClassName: 'pnl-val-hdr', className: 'pnl-val-cell' };

  class MainRevenueEstimationRlsPage {

    /* Validate all editable fields inside an oj-validation-group; show inline messages if invalid. */
    checkValidationGroup(trackerId) {
      const tracker = document.getElementById(trackerId);
      if (!tracker) return true;
      if (tracker.valid === 'valid') return true;
      tracker.showMessages();
      tracker.focusOn('@firstInvalidShown');
      return false;
    }

    /* Months to display for the selected year filter ('all' = every band, flattened) */
    _hcMonths(years, filter) {
      const bands = Array.isArray(years) ? years : [];
      if (!filter || filter === 'all') {
        return bands.reduce((acc, b) => acc.concat(b.months || []), []);
      }
      const band = bands.filter(b => b.groupId === filter)[0];
      return band ? (band.months || []) : [];
    }

    /* oj-table columns: frozen Metric label, one column per month, frozen Avg */
    getRlsHcColumns(years, filter) {
      const months = this._hcMonths(years, filter);
      const cols = [
        { headerText: 'Metric', field: 'metric', width: 110, sortable: 'disabled', resizable: 'disabled', frozenEdge: 'start' },
      ];
      months.forEach(m => cols.push({ headerText: m.label, field: m.monthId, width: 88, ...VAL }));
      cols.push({ headerText: 'Avg', field: '_avg', width: 80, ...VAL, frozenEdge: 'end' });
      return cols;
    }

    /* oj-table data: a single Headcount row across the selected months + average */
    getRlsHcDP(years, filter) {
      const months = this._hcMonths(years, filter);
      const sum = months.reduce((s, m) => s + (parseFloat(m.value) || 0), 0);
      const avg = months.length ? sum / months.length : 0;
      const row = { _id: 'hc', metric: 'Headcount', _avg: avg.toFixed(2) };
      months.forEach(m => { row[m.monthId] = m.value; });
      return new ArrayDataProvider([row], { keyAttributes: '_id' });
    }

    /* Wrap the plain options array as a DataProvider for oj-select-single */
    hcYearOptionsDP(opts) {
      return new ArrayDataProvider(Array.isArray(opts) ? opts : [], { keyAttributes: 'value' });
    }

    /* Selected-scope totals: a specific year's cost/revenue, or the grand total when 'all' */
    hcSelectedCost(years, grandTotal, filter) {
      if (!filter || filter === 'all') return grandTotal || '—';
      const band = (Array.isArray(years) ? years : []).filter(b => b.groupId === filter)[0];
      return band ? band.cost : (grandTotal || '—');
    }

    hcSelectedRevenue(years, grandTotal, filter) {
      if (!filter || filter === 'all') return grandTotal || '—';
      const band = (Array.isArray(years) ? years : []).filter(b => b.groupId === filter)[0];
      return band ? band.revenue : (grandTotal || '—');
    }
  }

  return MainRevenueEstimationRlsPage;
});
