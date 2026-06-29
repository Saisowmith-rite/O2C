/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['ojs/ojconverter-datetime', 'ojs/ojcontext'], (DateTimeConverter, Context) => {
  'use strict';

  var BASE_URL = 'https://ords-sit.rite.digital/ords/o2c_uat';

  class MainCustomerGroupsPage {

    async deleteGroup(groupId, page) {
      if (page) {
        var children = (page.variables.allCustomers || []).filter(function(c) {
          return Number(c.group_id) === Number(groupId);
        });
        if (children.length > 0) {
          throw new Error('Cannot delete: this group has ' + children.length + ' customer(s) assigned to it. Remove or reassign all customers first.');
        }
      }
      var resp = await fetch(BASE_URL + '/oc_customer_groups/' + groupId, {
        method: 'DELETE', credentials: 'include'
      });
      if (!resp.ok && resp.status !== 204) {
        var msg = 'Failed to delete group.';
        try {
          var body = await resp.json();
          var text = (body.message || '').toLowerCase();
          if (text.indexOf('child record found') !== -1 || text.indexOf('ora-02292') !== -1) {
            msg = 'Cannot delete: this group has customers assigned to it. Remove or reassign all customers first.';
          } else if (body.message) {
            msg = body.message;
          }
        } catch (e) { /* ignore */ }
        throw new Error(msg);
      }
    }

    async createGroup(groupName, actor) {
      var resp = await fetch(BASE_URL + '/oc_customer_groups/', {
        method: 'POST',
        credentials: 'include',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ group_name: groupName, status: 'Active', created_by: actor || 'VBCS_USER' })
      });
      var body = {};
      try { body = await resp.json(); } catch (e) {}
      if (!resp.ok && resp.status !== 201) {
        throw new Error(body.error || body.message || 'HTTP ' + resp.status);
      }
      return body;
    }

    async updateGroup(groupId, groupName, actor) {
      var resp = await fetch(BASE_URL + '/oc/masters/customer-groups/' + groupId, {
        method: 'PUT',
        credentials: 'include',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ groupName: groupName, updatedBy: actor || 'VBCS_USER' })
      });
      var body = {};
      try { body = await resp.json(); } catch (e) {}
      if (!resp.ok) {
        throw new Error(body.error || body.message || 'HTTP ' + resp.status);
      }
      return body;
    }

    async refreshGroups(page) {
      var resp = await fetch(BASE_URL + '/oc_customer_groups/?limit=1000&nocache=' + Date.now(), { credentials: 'include' });
      var groups = ((await resp.json()).items || []).sort(function(a, b) {
        return (b.created_on || '').localeCompare(a.created_on || '');
      });
      page.variables.allCustomerGroups = groups;
      page.variables.customerGroupsADP.data = groups;
    }

    notify(page, type, summary, message) {
      page.variables.notifyPayload = { type: type, summary: summary, message: message };
      page.variables.notifyTrigger = (page.variables.notifyTrigger || 0) + 1;
    }

    // Validate an oj-validation-group by id; on invalid, reveal inline messages and
    // focus the first invalid field. Returns true when valid.
    checkValidationGroup(trackerId) {
      var tracker = document.getElementById(trackerId || 'tracker');
      if (!tracker) return true;
      if (tracker.valid === 'valid') return true;
      tracker.showMessages();
      Context.getPageContext().getBusyContext().whenReady().then(function () {
        tracker.focusOn('@firstInvalidShown');
      });
      return false;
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

  MainCustomerGroupsPage.prototype.getGroupsSearchMapFilterCriterion = function (keywordFilterAttributes) {
    if (!this._groupsSearchMapFilterCriterion) {
      this._groupsSearchMapFilterCriterion = _buildMapFilterCriterion(keywordFilterAttributes);
    }
    return this._groupsSearchMapFilterCriterion;
  };

  return MainCustomerGroupsPage;
});
