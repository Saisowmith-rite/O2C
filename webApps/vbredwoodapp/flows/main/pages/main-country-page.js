/* Copyright (c) 2025, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainCountryPage {

    pageActivated() {
      const tryInject = (attempts) => {
        const ss = document.querySelector('oj-sp-smart-search');
        if (ss && ss.shadowRoot) {
          if (!ss.shadowRoot.querySelector('#o2c-ss-style')) {
            const s = document.createElement('style');
            s.id = 'o2c-ss-style';
            s.textContent = `
              :host {
                --oj-sp-smart-search-bar-bg-color: rgba(255,255,255,0.10) !important;
                --oj-sp-smart-search-bar-border-color: 255,255,255 !important;
                --oj-sp-smart-search-bar-border-opacity: 0.45 !important;
                --oj-sp-smart-search-border-width: 1px !important;
                --oj-sp-smart-search-border-style: solid !important;
                --oj-core-text-color-primary: #ffffff !important;
              }
            `;
            ss.shadowRoot.appendChild(s);
          }
        }
        if (attempts < 6) setTimeout(() => tryInject(attempts + 1), 300);
      };
      requestAnimationFrame(() => tryInject(0));
    }

  }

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

  MainCountryPage.prototype.getSearchMapFilterCriterion = function (keywordFilterAttributes) {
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

  MainCountryPage.prototype.getDateExample = function(appDateFormat) {
    if (appDateFormat === 'dd/MM/yyyy')  return 'e.g. 31/12/2026';
    if (appDateFormat === 'yyyy-MM-dd')  return 'e.g. 2026-12-31';
    if (appDateFormat === 'dd-MMM-yyyy') return 'e.g. 31-Dec-2026';
    return 'e.g. 12/31/2026';
  };

  MainCountryPage.prototype.formatDateForDisplay = function(isoDateStr, appDateFormat) {
    if (!isoDateStr) return '';
    var d = new Date(isoDateStr.split('T')[0] + 'T00:00:00');
    if (isNaN(d.getTime())) return isoDateStr;
    var day   = String(d.getDate()).padStart(2, '0');
    var month = String(d.getMonth() + 1).padStart(2, '0');
    var year  = d.getFullYear();
    var months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    var fmt = appDateFormat || 'MM/dd/yyyy';
    if (fmt === 'dd/MM/yyyy')  return day + '/' + month + '/' + year;
    if (fmt === 'yyyy-MM-dd')  return year + '-' + month + '-' + day;
    if (fmt === 'dd-MMM-yyyy') return day + '-' + months[d.getMonth()] + '-' + year;
    return month + '/' + day + '/' + year;
  };

  return MainCountryPage;
});
