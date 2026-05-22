/* Copyright (c) 2025, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  var BASE_URL = 'https://ords-sit.rite.digital/ords/cleanserite';

  class MainUsersPage {

    fixOverviewPageSpacing() {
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
          var mainSlot = root.querySelector('slot[name="main"]');
          if (mainSlot) {
            var p = mainSlot.parentElement;
            while (p && p !== root) {
              p.style.setProperty('overflow', 'visible', 'important');
              p.style.setProperty('max-width', 'none', 'important');
              p.style.setProperty('width', '100%', 'important');
              p.style.setProperty('padding-inline-start', '0px', 'important');
              p.style.setProperty('padding-inline-end', '0px', 'important');
              p.style.setProperty('padding-left', '0px', 'important');
              p.style.setProperty('padding-right', '0px', 'important');
              p = p.parentElement;
            }
          }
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
        var overviewEl = document.getElementById('usersHome');
        if (!overviewEl) {
          if (attempt < 20) { setTimeout(tryFix, 300); }
          return;
        }
        overviewEl.style.setProperty('--oj-sp-general-overview-page-search-height', '0px');
        overviewEl.style.setProperty('--oj-sp-general-overview-page-search-min-height', '0px');
        overviewEl.style.setProperty('--oj-private-sp-general-overview-page-search-height', '0px');
        overviewEl.style.setProperty('--oj-private-sp-general-overview-page-search-min-height', '0px');
        overviewEl.style.setProperty('overflow-x', 'hidden', 'important');
        if (overviewEl.shadowRoot) {
          walkShadow(overviewEl.shadowRoot);
        } else if (attempt < 20) {
          setTimeout(tryFix, 300);
        }
      }

      setTimeout(tryFix, 300);
    }

    fixSmartSearchPlaceholder(placeholderText) {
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
    }

    async fetchUsers() {
      var resp = await fetch(BASE_URL + '/oc/auth/users');
      if (!resp.ok) throw new Error('Failed to load users');
      var data = await resp.json();
      return data.items || [];
    }

    async inviteUser(email, fullName, role) {
      var resp = await fetch(BASE_URL + '/oc/auth/users', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: email, full_name: fullName, role: role || 'PM' })
      });
      var data = await resp.json();
      if (!resp.ok) throw new Error(data.error || 'Failed to invite user');
      return data;
    }

    async updateUser(userId, updates) {
      var resp = await fetch(BASE_URL + '/oc/auth/users/' + userId, {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(Object.assign({ user_id: userId }, updates))
      });
      if (!resp.ok) {
        var errData = {};
        try { errData = await resp.json(); } catch(e) {}
        throw new Error(errData.error || 'HTTP ' + resp.status);
      }
      try { return await resp.json(); } catch(e) { return {}; }
    }

    async resendInvite(userId) {
      var resp = await fetch(BASE_URL + '/oc/auth/resend-invite', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ user_id: userId })
      });
      var data = await resp.json();
      if (!resp.ok) throw new Error(data.error || 'Failed to resend invite');
      return data;
    }

    async resetPassword(userId) {
      var resp = await fetch(BASE_URL + '/oc/auth/reset-password', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ user_id: userId })
      });
      var data = {};
      try { data = await resp.json(); } catch(e) {}
      if (!resp.ok) throw new Error(data.error || 'Failed to reset password');
      return data;
    }

    formatDateTimeForDisplay(isoDateTimeStr, appDateFormat) {
      if (!isoDateTimeStr) return '';
      var d = new Date(isoDateTimeStr);
      if (isNaN(d.getTime())) return isoDateTimeStr;
      var day    = String(d.getDate()).padStart(2, '0');
      var month  = String(d.getMonth() + 1).padStart(2, '0');
      var year   = d.getFullYear();
      var months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
      var fmt = appDateFormat || 'MM/dd/yyyy';
      var datePart;
      if (fmt === 'dd/MM/yyyy')       datePart = day + '/' + month + '/' + year;
      else if (fmt === 'yyyy-MM-dd')  datePart = year + '-' + month + '-' + day;
      else if (fmt === 'dd-MMM-yyyy') datePart = day + '-' + months[d.getMonth()] + '-' + year;
      else                            datePart = month + '/' + day + '/' + year;
      return datePart + '  ' + d.toLocaleTimeString();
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

  function _buildMapFilterCriterion(keywordFilterAttributes) {
    return fc => {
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

  MainUsersPage.prototype.getSearchMapFilterCriterion = function (keywordFilterAttributes) {
    if (!this._searchMapFilterCriterion) {
      this._searchMapFilterCriterion = _buildMapFilterCriterion(keywordFilterAttributes);
    }
    return this._searchMapFilterCriterion;
  };

  return MainUsersPage;
});
