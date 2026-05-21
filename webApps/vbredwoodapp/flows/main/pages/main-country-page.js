/* Copyright (c) 2025, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainCountryPage {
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

  /* Replace "Ask Oracle" label with custom placeholder text in the smart search.
     Traverses both light DOM and shadow DOM since OJ SP components use shadow DOM internally. */
  MainCountryPage.prototype.fixSmartSearchPlaceholder = function(placeholderText) {
    var attempt = 0;
    var maxAttempts = 30;

    function _walkAndHide(root) {
      try {
        root.querySelectorAll('*').forEach(function(el) {
          var cls = (typeof el.className === 'string' ? el.className : '').toLowerCase();
          if (cls.indexOf('oracle') !== -1 || cls.indexOf('ask-oracle') !== -1) {
            el.style.setProperty('display', 'none', 'important');
          }
          var txt = el.childNodes.length === 1 && el.childNodes[0].nodeType === 3
            ? el.childNodes[0].nodeValue.trim() : '';
          if (txt === 'Ask Oracle') {
            el.style.setProperty('display', 'none', 'important');
          }
          if (el.shadowRoot) { _walkAndHide(el.shadowRoot); }
        });
      } catch (e) { /* cross-origin shadow root — skip */ }
    }

    function _findInput(root) {
      var inp = root.querySelector('input');
      if (inp) return inp;
      var found = null;
      try {
        root.querySelectorAll('*').forEach(function(el) {
          if (!found && el.shadowRoot) { found = _findInput(el.shadowRoot); }
        });
      } catch (e) { /* ignore */ }
      return found;
    }

    function tryFix() {
      attempt++;
      var ssEl = document.querySelector('oj-sp-smart-search');
      if (!ssEl) {
        if (attempt < maxAttempts) { setTimeout(tryFix, 300); }
        return;
      }
      _walkAndHide(ssEl);
      var input = _findInput(ssEl);
      if (input) {
        input.setAttribute('placeholder', placeholderText);
      }
    }
    setTimeout(tryFix, 600);
  };

  /* Keep smart-search filter chips visible after focus leaves.
     Strategy: find oj-chip elements by traversing shadow DOM, then walk each
     chip's ancestor chain and un-hide any element that JET hid on blur. */
  MainCountryPage.prototype.keepSmartSearchChipsVisible = function() {

    /* Recursively find all oj-chip elements across shadow DOM boundaries */
    function _findAllChips(root, chips) {
      try {
        root.querySelectorAll('oj-chip').forEach(function(c) { chips.push(c); });
        root.querySelectorAll('*').forEach(function(el) {
          if (el.shadowRoot) { _findAllChips(el.shadowRoot, chips); }
        });
      } catch(e) {}
    }

    /* Walk up from a chip element, crossing shadow DOM host boundaries,
       and force every hidden ancestor to become visible. Stop at ssEl. */
    function _unhideChainUp(el, ssEl) {
      var depth = 0;
      while (el && el !== ssEl && depth < 15) {
        var cs = window.getComputedStyle(el);
        if (cs.display === 'none' || cs.visibility === 'hidden' || el.style.display === 'none') {
          el.style.setProperty('display', 'inline-flex', 'important');
          el.style.setProperty('visibility', 'visible', 'important');
          el.style.setProperty('max-height', 'none', 'important');
          el.style.setProperty('overflow', 'visible', 'important');
        }
        /* Cross shadow DOM boundary if needed */
        var parent = el.parentElement;
        if (!parent) {
          var root = el.getRootNode();
          parent = (root && root.host) ? root.host : null;
        }
        el = parent;
        depth++;
      }
    }

    function _forceChipsVisible(ssEl) {
      var chips = [];
      _findAllChips(ssEl, chips);
      chips.forEach(function(chip) { _unhideChainUp(chip, ssEl); });
    }

    var attempt = 0;
    function trySetup() {
      attempt++;
      var ssEl = document.querySelector('oj-sp-smart-search');
      if (!ssEl) {
        if (attempt < 20) { setTimeout(trySetup, 500); }
        return;
      }
      /* On blur, wait for JET to finish hiding, then restore chip visibility */
      ssEl.addEventListener('focusout', function() {
        setTimeout(function() { _forceChipsVisible(ssEl); }, 150);
      });
      /* Also poll every 500ms as a safety net for any missed hide events */
      setInterval(function() { _forceChipsVisible(ssEl); }, 500);
    }
    setTimeout(trySetup, 800);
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
