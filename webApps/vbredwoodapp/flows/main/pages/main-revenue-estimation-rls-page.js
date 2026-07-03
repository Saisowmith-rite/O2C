/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['ojs/ojarraydataprovider', 'ojs/ojcontext'], (ArrayDataProvider, Context) => {
  'use strict';

  /* Right-aligned value/header styling — reuse the shared P&L table helpers */
  const VAL = { sortable: 'disabled', resizable: 'disabled', headerClassName: 'pnl-val-hdr', className: 'pnl-val-cell' };

  /* ─── Smart-search filter-criterion helpers (shared pattern, mirrors the Rate Cards list) ─── */
  function _deepClone(fc) {
    return JSON.parse(JSON.stringify(fc));
  }

  function _findKeywordFilters(filterCriterion, keywords) {
    if (!filterCriterion) { return null; }
    if (filterCriterion.text && filterCriterion.matchBy === 'phrase') {
      keywords.push(filterCriterion.text);
      return true;
    }
    if (Array.isArray(filterCriterion.criteria)) {
      const { criteria } = filterCriterion;
      for (let i = criteria.length - 1; i > -1; i--) {
        if (_findKeywordFilters(criteria[i], keywords)) {
          criteria.splice(i, 1);
        }
      }
    }
    return false;
  }

  function _normalizeCompoundFilter(filter) {
    if (!filter || !filter.criteria || filter.criteria.length === 0) { return null; }
    if (filter.criteria.length === 1) { return filter.criteria[0]; }
    return filter;
  }

  function _splitIntoWords(text) {
    let tokens = text.split(/\W/);
    tokens = Array.isArray(tokens) ? tokens : [];
    for (let i = tokens.length - 1; i > -1; i--) {
      if (!tokens[i]) { tokens.splice(i, 1); }
    }
    return tokens;
  }

  function _buildKeywordToFilter(keywordFilterAttributes, text) {
    const criteria = [];
    keywordFilterAttributes.forEach(attributeName => {
      _splitIntoWords(text).forEach(val => {
        criteria.push({ op: '$co', attribute: attributeName, value: val });
      });
    });
    return _normalizeCompoundFilter({ op: '$or', criteria });
  }

  function _convertAttributeFilterToAttributeFilterExpr(fc) {
    if (!fc.op || fc.attribute || typeof fc.value !== 'object') { return fc; }
    const path = [];
    let value = fc.value;
    let done = true;
    do {
      const keys = Object.keys(value);
      const key = keys[0];
      value = value[key];
      path.push(key);
      done = (value === null || Array.isArray(value) || typeof value !== 'object');
    } while (!done);
    return { op: fc.op, attribute: path.join('.'), value };
  }

  function _convertToRAMP(fc) {
    if (!fc) { return fc; }
    if (!Array.isArray(fc.criteria)) {
      return _convertAttributeFilterToAttributeFilterExpr(fc);
    }
    if (Array.isArray(fc.criteria) && fc.op) {
      for (let i = 0; i < fc.criteria.length; i++) {
        let f = fc.criteria[i];
        fc.criteria[i] = Array.isArray(f.criteria) ? _convertToRAMP(f) : _convertAttributeFilterToAttributeFilterExpr(f);
      }
    }
    return fc;
  }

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

    /* Smart-search: maps the smart-search filter criterion into a RAMP attribute filter,
       expanding free-text keywords into $co matches across KEYWORD_FILTER_ATTRIBUTES. */
    getSearchMapFilterCriterion(keywordFilterAttributes) {
      if (!this._searchMapFilterCriterion) {
        this._searchMapFilterCriterion = fc => {
          if (!fc) { return null; }
          const filterCriterion = _deepClone(fc);
          const criteria = [];

          const keywords = [];
          _findKeywordFilters(filterCriterion, keywords);

          if (Array.isArray(filterCriterion.criteria) && filterCriterion.$tag === '_root_') {
            filterCriterion.criteria.forEach(f => { criteria.push(f); });
          } else if (keywords.length === 0) {
            criteria.push(filterCriterion);
          }

          keywords.forEach(text => {
            const filter = _buildKeywordToFilter(keywordFilterAttributes, text);
            if (filter) { criteria.push(filter); }
          });

          return _convertToRAMP(_normalizeCompoundFilter({ op: '$and', criteria }));
        };
      }
      return this._searchMapFilterCriterion;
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

    /* Month objects for the selected year filter — SAME references as
       newRls_headcountYears, so editing $current.data.value writes straight back. */
    getHcMonthsArray(years, filter) {
      return this._hcMonths(years, filter);
    }

    /* Average headcount across the selected months (2 dp) for the Avg cell. */
    hcAvg(years, filter) {
      const months = this._hcMonths(years, filter);
      const sum = months.reduce((s, m) => s + (parseFloat(m.value) || 0), 0);
      return (months.length ? sum / months.length : 0).toFixed(2);
    }

    /* oj-table columns: frozen Metric label, one column per month, frozen Avg */
    getRlsHcColumns(years, filter) {
      const months = this._hcMonths(years, filter);
      const cols = [
        { headerText: 'Metric', field: 'metric', width: 110, sortable: 'disabled', resizable: 'disabled', frozenEdge: 'start' },
      ];
      months.forEach(m => cols.push({ headerText: m.label, field: m.monthId, width: 96, ...VAL, template: 'hcCellTmpl' }));
      cols.push({ headerText: 'Avg', field: '_avg', width: 80, ...VAL, frozenEdge: 'end' });
      return cols;
    }

    /* oj-table data: a single Headcount row across the selected months + average */
    getRlsHcDP(years, filter) {
      const months = this._hcMonths(years, filter);
      const sum = months.reduce((s, m) => s + (parseFloat(m.value) || 0), 0);
      const avg = months.length ? sum / months.length : 0;
      const row = { _id: 'hc', metric: 'Headcount', _avg: avg.toFixed(2) };
      months.forEach(m => { row[m.monthId] = parseInt(m.value, 10) || 0; });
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

    /* Monthly Headcount & Cost / Revenue Summary — narrow the month columns down
       to a single year (each column carries a numeric `year`, set in loadRlsChain.js).
       The Role column (no `year`) always stays; 'all'/empty keeps every column. */
    filterMonthlySummaryColumns(allColumns, yearFilter) {
      const cols = Array.isArray(allColumns) ? allColumns : [];
      if (!yearFilter || yearFilter === 'all') return cols;
      const year = Number(yearFilter);
      return cols.filter(c => c.year == null || c.year === year);
    }
  }

  return MainRevenueEstimationRlsPage;
});
