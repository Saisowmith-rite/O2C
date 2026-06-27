/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainProjMasterPage {}

  // Validate all editable fields inside an oj-validation-group; show inline messages if invalid.
  MainProjMasterPage.prototype.checkValidationGroup = function (trackerId) {
    var tracker = document.getElementById(trackerId);
    if (!tracker) return true;
    if (tracker.valid === 'valid') return true;
    tracker.showMessages();
    tracker.focusOn('@firstInvalidShown');
    return false;
  };

  const MONTHS = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

  // Format an ISO date (yyyy-mm-dd) for display as DD-Mon-YYYY.
  MainProjMasterPage.prototype.fmtDate = function (iso) {
    if (!iso) return '—';
    var s = String(iso).substring(0, 10);
    var p = s.split('-');
    if (p.length !== 3) return iso;
    var y = p[0], m = parseInt(p[1], 10), d = p[2];
    if (isNaN(m) || m < 1 || m > 12) return iso;
    return d + '-' + MONTHS[m - 1] + '-' + y;
  };

  // Filter the preloaded opportunity list down to the selected client, by matching
  // each opportunity's client_id against the customer_id resolved from clientMap.
  // Mirrors the item -> unit derivation on the rate-card line dialog (preload + filter).
  MainProjMasterPage.prototype.oppsForClient = function (allOpps, clientMap, clientName) {
    var cid = (clientMap || {})[clientName];
    if (cid == null) return [];
    return (allOpps || [])
      .filter(function (o) { return Number(o.client_id) === Number(cid); })
      .map(function (o) { return { value: o.opportunity_name, label: o.opportunity_name }; });
  };

  // ── Smart-search filter-criterion mapping (keyword search across attributes) ──
  function _deepClone(fc) { return JSON.parse(JSON.stringify(fc)); }

  function _findKeywordFilters(filterCriterion, keywords) {
    if (!filterCriterion) return null;
    if (filterCriterion.text && filterCriterion.matchBy === 'phrase') {
      keywords.push(filterCriterion.text);
      return true;
    }
    if (Array.isArray(filterCriterion.criteria)) {
      const { criteria } = filterCriterion;
      for (let i = criteria.length - 1; i > -1; i--) {
        if (_findKeywordFilters(criteria[i], keywords)) criteria.splice(i, 1);
      }
    }
    return false;
  }

  function _normalizeCompoundFilter(filter) {
    if (!filter || !filter.criteria || filter.criteria.length === 0) return null;
    if (filter.criteria.length === 1) return filter.criteria[0];
    return filter;
  }

  function _splitIntoWords(text) {
    let tokens = text.split(/\W/);
    tokens = Array.isArray(tokens) ? tokens : [];
    for (let i = tokens.length - 1; i > -1; i--) {
      if (!tokens[i]) tokens.splice(i, 1);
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
    if (!fc.op || fc.attribute || typeof fc.value !== 'object') return fc;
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
    if (!fc) return fc;
    if (!Array.isArray(fc.criteria)) return _convertAttributeFilterToAttributeFilterExpr(fc);
    if (Array.isArray(fc.criteria) && fc.op) {
      for (let i = 0; i < fc.criteria.length; i++) {
        const f = fc.criteria[i];
        fc.criteria[i] = Array.isArray(f.criteria) ? _convertToRAMP(f) : _convertAttributeFilterToAttributeFilterExpr(f);
      }
    }
    return fc;
  }

  MainProjMasterPage.prototype.getSearchMapFilterCriterion = function (keywordFilterAttributes) {
    if (!this._searchMapFilterCriterion) {
      this._searchMapFilterCriterion = fc => {
        if (!fc) return null;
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
          if (filter) criteria.push(filter);
        });
        return _convertToRAMP(_normalizeCompoundFilter({ op: '$and', criteria }));
      };
    }
    return this._searchMapFilterCriterion;
  };

  return MainProjMasterPage;
});
