/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['ojs/ojconverter-datetime'], (DateTimeConverter) => {
  'use strict';

  var BASE_URL = 'https://ords-sit.rite.digital/ords/o2c_dev';

  class MainCustomerPage {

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

    async refreshGroups(page) {
      // Same endpoint as fetchCustomerGroupsChain (module GET, items_per_page 0,
      // cache-busted) — the old /oc_customer_groups/ auto-REST call served a
      // stale 304 from cache after deletes and capped the list at 25 rows.
      var resp = await fetch(BASE_URL + '/oc/masters/customer-groups?nocache=' + Date.now(),
        { credentials: 'include', headers: { 'Accept': 'application/json' } });
      var groups = ((await resp.json()).items || []).sort(function(a, b) {
        return (a.created_on || '').localeCompare(b.created_on || '');
      });
      var map = {}, opts = [];
      groups.forEach(function(g) {
        map[g.group_id] = g.group_name;
        opts.push({ value: g.group_name, label: g.group_name });
      });
      page.variables.allCustomerGroups        = groups;
      page.variables.customerGroupsLovADP.data = groups;
      page.variables.groupsMap                = map;
      page.variables.groupOptionsADP.data     = opts;
      var stat = page.variables.filterGroupsStatus;
      page.variables.customerGroupsADP.data   = groups.filter(function(r) {
        return !stat || r.status === stat;
      });
    }

    async deleteCustomer(customerId) {
      var resp = await fetch(BASE_URL + '/oc_customers/' + customerId, {
        method: 'DELETE', credentials: 'include'
      });
      if (!resp.ok && resp.status !== 204) {
        var msg = 'Failed to delete customer.';
        try {
          var body = await resp.json();
          var text = (body.message || '').toLowerCase();
          if (text.indexOf('child record found') !== -1 || text.indexOf('ora-02292') !== -1) {
            msg = 'Cannot delete: this customer has associated rate cards. Remove all rate cards first.';
          } else if (body.message) {
            msg = body.message;
          }
        } catch (e) { /* ignore */ }
        throw new Error(msg);
      }
    }

    async refreshCustomers(page) {
      // Same endpoint as fetchCustomersChain (module GET, items_per_page 0,
      // cache-busted) — the old /oc_customers/ auto-REST call served a stale
      // 304 from cache after deletes and capped the list at 25 rows.
      var resp = await fetch(BASE_URL + '/oc/masters/customers?nocache=' + Date.now(),
        { credentials: 'include', headers: { 'Accept': 'application/json' } });
      var customers = ((await resp.json()).items || []).sort(function(a, b) {
        return (a.created_on || '').localeCompare(b.created_on || '');
      });
      var map = page.variables.groupsMap || {};
      customers.forEach(function(c) { c.group_name = map[c.group_id] || ''; });
      page.variables.allCustomers = customers;
      var grp  = page.variables.filterCustomersGroup;
      var stat = page.variables.filterCustomersStatus;
      page.variables.customersADP.data = customers.filter(function(r) {
        if (grp  && r.group_name !== grp)  return false;
        if (stat && r.status     !== stat) return false;
        return true;
      });
    }

    getDateConverter(appDateFormat) {
      return new DateTimeConverter.IntlDateTimeConverter({ pattern: appDateFormat || 'yyyy-MM-dd' });
    }

    getDateExample(appDateFormat) {
      if (appDateFormat === 'dd/MM/yyyy')  return 'e.g. 31/12/2026';
      if (appDateFormat === 'yyyy-MM-dd')  return 'e.g. 2026-12-31';
      if (appDateFormat === 'dd-MMM-yyyy') return 'e.g. 31-Dec-2026';
      return 'e.g. 12/31/2026';
    }

    notify(page, type, summary, message) {
      page.variables.notifyPayload = { type: type, summary: summary, message: message };
      page.variables.notifyTrigger = (page.variables.notifyTrigger || 0) + 1;
    }

    formatDateForDisplay(isoDateStr, appDateFormat) {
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

  MainCustomerPage.prototype.getGroupsSearchMapFilterCriterion = function (keywordFilterAttributes) {
    if (!this._groupsSearchMapFilterCriterion) {
      this._groupsSearchMapFilterCriterion = _buildMapFilterCriterion(keywordFilterAttributes);
    }
    return this._groupsSearchMapFilterCriterion;
  };

  MainCustomerPage.prototype.getCustomersSearchMapFilterCriterion = function (keywordFilterAttributes) {
    if (!this._customersSearchMapFilterCriterion) {
      this._customersSearchMapFilterCriterion = _buildMapFilterCriterion(keywordFilterAttributes);
    }
    return this._customersSearchMapFilterCriterion;
  };

  return MainCustomerPage;
});
