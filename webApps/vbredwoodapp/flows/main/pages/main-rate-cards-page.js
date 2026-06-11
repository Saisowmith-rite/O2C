/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainRateCardsPage {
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

  MainRateCardsPage.prototype.fixOverviewPageSpacing = function() {
    var attempt = 0;

    function collapseEl(el) {
      el.style.setProperty('display', 'none', 'important');
      el.style.setProperty('height', '0', 'important');
      el.style.setProperty('min-height', '0', 'important');
      el.style.setProperty('padding', '0', 'important');
      el.style.setProperty('margin', '0', 'important');
      el.style.setProperty('overflow', 'hidden', 'important');
    }

    function walkShadow(root) {
      if (!root) { return; }
      try {
        root.querySelectorAll('.oj-sp-header-general-overview-with-search-padding-top').forEach(function(el) {
          el.style.setProperty('padding-top', '0', 'important');
          el.style.setProperty('height', '0', 'important');
          el.style.setProperty('min-height', '0', 'important');
          el.style.setProperty('overflow', 'hidden', 'important');
        });
        root.querySelectorAll('.oj-sp-header-general-overview-secondary-row').forEach(function(el) {
          el.style.setProperty('padding-top', '0', 'important');
          el.style.setProperty('height', '0', 'important');
          el.style.setProperty('min-height', '0', 'important');
          el.style.setProperty('overflow', 'hidden', 'important');
        });
        var searchSlot = root.querySelector('slot[name="search"]');
        if (searchSlot) {
          collapseEl(searchSlot);
          if (searchSlot.parentElement) { collapseEl(searchSlot.parentElement); }
        }
        root.querySelectorAll('*').forEach(function(el) {
          try { if (el.shadowRoot) { walkShadow(el.shadowRoot); } } catch(e) {}
        });
      } catch(e) {}
    }

    function tryFix() {
      attempt++;
      var overviewEl = document.getElementById('rateCardsHome');
      if (!overviewEl) {
        if (attempt < 20) { setTimeout(tryFix, 300); }
        return;
      }
      overviewEl.style.setProperty('--oj-sp-general-overview-page-search-height', '0px');
      overviewEl.style.setProperty('--oj-sp-general-overview-page-search-min-height', '0px');
      overviewEl.style.setProperty('--oj-private-sp-general-overview-page-search-height', '0px');
      overviewEl.style.setProperty('--oj-private-sp-general-overview-page-search-min-height', '0px');
      if (overviewEl.shadowRoot) {
        walkShadow(overviewEl.shadowRoot);
      } else if (attempt < 20) {
        setTimeout(tryFix, 300);
      }
    }

    setTimeout(tryFix, 300);
  };

  MainRateCardsPage.prototype.clearSmartSearchChips = function() {
    var ssEl = document.getElementById('rateCardsSmartSearch') || document.querySelector('oj-sp-smart-search');
    if (!ssEl) return;
    var chipSel = 'oj-sp-filter-pill,oj-sp-filter-token,oj-chip,oj-c-chip,oj-c-chip-item,[class*="chip"],[class*="token"],[class*="filter-pill"],[class*="filter-token"]';
    function walk(root, depth) {
      if (!root || depth > 20) return;
      try {
        root.querySelectorAll(chipSel).forEach(function(el) {
          var btns = Array.from(el.querySelectorAll('button,[role=button]'));
          if (el.shadowRoot) btns = btns.concat(Array.from(el.shadowRoot.querySelectorAll('button,[role=button]')));
          btns.forEach(function(btn) { try { btn.click(); } catch(e) {} });
        });
        root.querySelectorAll('button,[role=button]').forEach(function(btn) {
          var info = ((btn.className || '') + ' ' + (btn.getAttribute('aria-label') || '') + ' ' + (btn.getAttribute('title') || '')).toLowerCase();
          if (info.indexOf('remov') > -1 || info.indexOf('delet') > -1 || info.indexOf('dismiss') > -1 || info.indexOf('close') > -1) {
            try { btn.click(); } catch(e) {}
          }
        });
        root.querySelectorAll('*').forEach(function(el) {
          if (el.shadowRoot) walk(el.shadowRoot, depth + 1);
        });
      } catch(e) {}
    }
    walk(ssEl.shadowRoot || ssEl, 0);
  };

  MainRateCardsPage.prototype.fixSmartSearchPlaceholder = function(placeholderText) {
    var attempt = 0;
    var maxAttempts = 30;

    function _walkAndHide(root) {
      try {
        root.querySelectorAll('*').forEach(function(el) {
          var cls = (typeof el.className === 'string' ? el.className : '').toLowerCase();
          if (cls.indexOf('oracle') !== -1 || cls.indexOf('ask-oracle') !== -1 ||
              cls.indexOf('suggestions') !== -1 || cls.indexOf('search-attributes') !== -1) {
            el.style.setProperty('display', 'none', 'important');
          }
          var txt = el.childNodes.length === 1 && el.childNodes[0].nodeType === 3
            ? el.childNodes[0].nodeValue.trim() : '';
          if (txt === 'Ask Oracle') { el.style.setProperty('display', 'none', 'important'); }
          if (el.shadowRoot) { _walkAndHide(el.shadowRoot); }
        });
      } catch (e) {}
    }

    function _findInput(root) {
      var inp = root.querySelector('input');
      if (inp) return inp;
      var found = null;
      try {
        root.querySelectorAll('*').forEach(function(el) {
          if (!found && el.shadowRoot) { found = _findInput(el.shadowRoot); }
        });
      } catch (e) {}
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
      if (input) { input.setAttribute('placeholder', placeholderText); }
    }
    setTimeout(tryFix, 600);
  };

  MainRateCardsPage.prototype.getSearchMapFilterCriterion = function (keywordFilterAttributes) {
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

  return MainRateCardsPage;
});
