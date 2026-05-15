/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['ojs/ojconverter-datetime'], (DateTimeConverter) => {
  'use strict';

  var BASE_URL = 'https://ords-sit.rite.digital/ords/cleanserite';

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
      var resp = await fetch(BASE_URL + '/oc_customer_groups/', { credentials: 'include' });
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
      var resp = await fetch(BASE_URL + '/oc_customers/', { credentials: 'include' });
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

  return MainCustomerPage;
});
