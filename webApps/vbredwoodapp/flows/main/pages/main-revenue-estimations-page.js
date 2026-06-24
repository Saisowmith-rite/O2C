/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['ojs/ojconverter-datetime', 'ojs/ojcontext'], (DateTimeConverter, Context) => {
  'use strict';

  class MainRevenueEstimationsPage {}

  MainRevenueEstimationsPage.prototype.getDateConverter = function(appDateFormat) {
    return new DateTimeConverter.IntlDateTimeConverter({ pattern: appDateFormat || 'yyyy-MM-dd' });
  };

  // Earliest Project Start Date a new estimation may use: today minus 3 months.
  // Backdating beyond this is blocked in the date picker and by validation.
  // Returned as an ISO date string (yyyy-MM-dd), which is what oj-input-date's
  // `min` attribute expects regardless of the display converter.
  MainRevenueEstimationsPage.prototype.getMinStartDate = function() {
    var d = new Date();
    d.setMonth(d.getMonth() - 3);
    var m = String(d.getMonth() + 1).padStart(2, '0');
    var day = String(d.getDate()).padStart(2, '0');
    return d.getFullYear() + '-' + m + '-' + day;
  };

  // Earliest date allowed for Project End Date / Transition End Date: the day
  // after the chosen Project Start Date, so both must fall strictly after it.
  // Returns null when no start date is set yet (no constraint). startDate is an
  // ISO string (yyyy-MM-dd or yyyy-MM-ddTHH:mm:ss) as stored by oj-input-date.
  MainRevenueEstimationsPage.prototype.getMinEndDate = function(startDate) {
    if (!startDate) { return null; }
    var parts = String(startDate).substring(0, 10).split('-');
    var y = parseInt(parts[0], 10), mo = parseInt(parts[1], 10), d = parseInt(parts[2], 10);
    if (isNaN(y) || isNaN(mo) || isNaN(d)) { return null; }
    var dt = new Date(y, mo - 1, d + 1); // +1 day; Date normalizes month/year rollover
    var m = String(dt.getMonth() + 1).padStart(2, '0');
    var day = String(dt.getDate()).padStart(2, '0');
    return dt.getFullYear() + '-' + m + '-' + day;
  };

  // Latest date allowed for Transition End Date: the transition period
  // (Transition End Date - Project Start Date) may be at most 12 months, so the
  // cap is Project Start Date + 12 calendar months (inclusive). Returns null
  // when no start date is set yet (no constraint). startDate is an ISO string.
  MainRevenueEstimationsPage.prototype.getMaxTransitionDate = function(startDate) {
    if (!startDate) { return null; }
    var parts = String(startDate).substring(0, 10).split('-');
    var y = parseInt(parts[0], 10), mo = parseInt(parts[1], 10), d = parseInt(parts[2], 10);
    if (isNaN(y) || isNaN(mo) || isNaN(d)) { return null; }
    var dt = new Date(y, mo - 1 + 12, d); // +12 months; Date normalizes year rollover
    var m = String(dt.getMonth() + 1).padStart(2, '0');
    var day = String(dt.getDate()).padStart(2, '0');
    return dt.getFullYear() + '-' + m + '-' + day;
  };

  // Latest date allowed for Project End Date: the overall project duration
  // (Project End Date - Project Start Date) may be at most 7 years, so the cap
  // is Project Start Date + 7 years (inclusive). Returns null when no start date
  // is set yet (no constraint). startDate is an ISO string.
  MainRevenueEstimationsPage.prototype.getMaxEndDate = function(startDate) {
    if (!startDate) { return null; }
    var parts = String(startDate).substring(0, 10).split('-');
    var y = parseInt(parts[0], 10), mo = parseInt(parts[1], 10), d = parseInt(parts[2], 10);
    if (isNaN(y) || isNaN(mo) || isNaN(d)) { return null; }
    var dt = new Date(y + 7, mo - 1, d); // +7 years; Date normalizes day rollover
    var m = String(dt.getMonth() + 1).padStart(2, '0');
    var day = String(dt.getDate()).padStart(2, '0');
    return dt.getFullYear() + '-' + m + '-' + day;
  };

  // Validate an oj-validation-group by id. On invalid, reveal the inline messages
  // under each field and focus the first invalid one. Returns true when valid.
  MainRevenueEstimationsPage.prototype.checkValidationGroup = function(trackerId) {
    var tracker = document.getElementById(trackerId || 'tracker');
    if (!tracker) return true;
    if (tracker.valid === 'valid') return true;
    tracker.showMessages();
    Context.getPageContext().getBusyContext().whenReady().then(function () {
      tracker.focusOn('@firstInvalidShown');
    });
    return false;
  };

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

  MainRevenueEstimationsPage.prototype.getSearchMapFilterCriterion = function (keywordFilterAttributes) {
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
  };

  return MainRevenueEstimationsPage;
});
