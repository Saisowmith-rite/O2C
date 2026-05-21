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

  /* Force smart-search chips to remain visible after focus leaves the bar.
     JET collapses the criterion row on blur; we walk shadow DOM to re-show it. */
  MainCountryPage.prototype.keepSmartSearchChipsVisible = function() {
    var _observer = null;

    function _collectCriterionContainers(root, out) {
      try {
        root.querySelectorAll('*').forEach(function(el) {
          var cls = (typeof el.className === 'string' ? el.className : '').toLowerCase();
          /* Match JET's criterion / chip row containers but skip suggestions / count-badge */
          if ((cls.indexOf('criterion') !== -1 || cls.indexOf('chip') !== -1) &&
              cls.indexOf('suggestion') === -1 &&
              cls.indexOf('count') === -1) {
            out.push(el);
          }
          if (el.shadowRoot) { _collectCriterionContainers(el.shadowRoot, out); }
        });
      } catch (e) { /* cross-origin shadow root */ }
    }

    function _showNonEmptyContainers(ssEl) {
      var containers = [];
      _collectCriterionContainers(ssEl, containers);
      containers.forEach(function(el) {
        /* Only show if the element has chip children (i.e. filter is active) */
        if (el.children && el.children.length > 0) {
          el.style.setProperty('display', 'inline-flex', 'important');
          el.style.setProperty('visibility', 'visible', 'important');
          el.style.setProperty('max-height', 'none', 'important');
          el.style.setProperty('overflow', 'visible', 'important');
        }
      });
    }

    function _attachObserver(ssEl) {
      if (_observer) { _observer.disconnect(); }
      var _suppressing = false;
      /* MutationObserver: whenever JET hides a chip container, re-show it */
      _observer = new MutationObserver(function(mutations) {
        if (_suppressing) return;
        mutations.forEach(function(m) {
          if (m.type === 'attributes' && m.attributeName === 'style') {
            var target = m.target;
            var cls = (typeof target.className === 'string' ? target.className : '').toLowerCase();
            if ((cls.indexOf('criterion') !== -1 || cls.indexOf('chip') !== -1) &&
                cls.indexOf('suggestion') === -1 && cls.indexOf('count') === -1) {
              /* Only act if element has chip children and is currently hidden */
              var hidden = (window.getComputedStyle(target).display === 'none' ||
                            target.style.display === 'none' ||
                            window.getComputedStyle(target).visibility === 'hidden');
              if (hidden && target.children && target.children.length > 0) {
                _suppressing = true;
                target.style.setProperty('display', 'inline-flex', 'important');
                target.style.setProperty('visibility', 'visible', 'important');
                _suppressing = false;
              }
            }
          }
        });
      });

      /* Observe all chip container descendants for style changes */
      var containers = [];
      _collectCriterionContainers(ssEl, containers);
      containers.forEach(function(el) {
        _observer.observe(el, { attributes: true, attributeFilter: ['style', 'class'] });
      });

      /* Also re-run on focusout in case new chip elements appear */
      ssEl.addEventListener('focusout', function() {
        requestAnimationFrame(function() {
          _showNonEmptyContainers(ssEl);
          /* Re-attach observer in case DOM changed */
          _attachObserver(ssEl);
        });
      });
    }

    var attempt = 0;
    function trySetup() {
      attempt++;
      var ssEl = document.querySelector('oj-sp-smart-search');
      if (!ssEl) {
        if (attempt < 20) { setTimeout(trySetup, 500); }
        return;
      }
      _attachObserver(ssEl);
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
