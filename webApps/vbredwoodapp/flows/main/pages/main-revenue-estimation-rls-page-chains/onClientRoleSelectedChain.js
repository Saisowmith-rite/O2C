/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class onClientRoleSelectedChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var roleId    = $page.variables.newRls_clientRole;
      var countryId = $page.variables.newRls_country;

      // Auto-populate Role Name and Grade from the raw roles cache
      if (roleId) {
        var rawRoles = $page.variables.masterCorpRolesRaw || [];
        var matched  = rawRoles.find(function(r) { return r.role_id === roleId; });
        if (matched) {
          $page.variables.newRls_roleName = matched.role_name || '';
          $page.variables.newRls_grade    = matched.grade     || '';
        }
      }

      // Only fetch corp rates when both role and country are selected
      if (!roleId || !countryId) return;

      /* Run corp-rates and RC bill-rate lookups in parallel using direct fetch()
         so URL parameter names match ORDS bind variables exactly. */
      var corpRateItems = [], rcBillRate = null;
      try {
        var ORDS_BASE    = 'https://ords-sit.rite.digital/ords/o2c_uat';
        var estimationId = $page.variables.estimationId;

        var corpRatesUrl = ORDS_BASE + '/oc/estimations/corp-rates' +
                           '?roleId='    + encodeURIComponent(roleId) +
                           '&countryId=' + encodeURIComponent(countryId);
        var rcLookupUrl  = ORDS_BASE + '/oc/estimations/' +
                           estimationId + '/rc-bill-rate' +
                           '?corp_role_id=' + encodeURIComponent(roleId) +
                           '&country_id='   + encodeURIComponent(countryId);

        var [corpJson, rcResp] = await Promise.all([
          fetch(corpRatesUrl, { credentials: 'include', headers: { 'Accept': 'application/json' } })
            .then(function(r) { return r.ok ? r.json() : null; })
            .catch(function()  { return null; }),
          fetch(rcLookupUrl,  { credentials: 'include', headers: { 'Accept': 'application/json' } })
            .then(function(r) { return r.ok ? r.json() : null; })
            .catch(function()  { return null; })
        ]);

        corpRateItems = (corpJson && corpJson.items) || [];

        if (rcResp && rcResp.bill_rate_per_hour != null) {
          rcBillRate = rcResp.bill_rate_per_hour;
        }
      } catch (err) {
        // Non-blocking
      }

      try {
        var currencyCode = $page.variables.currencyCode || 'INR';
        var items = corpRateItems.filter(function(r) { return r.currency_code === currencyCode; });

        if (items.length === 0) {
          /* Clear stale value from any previously selected role */
          $page.variables.newRls_corpRate = '';
          await Actions.fireNotificationEvent(context, {
            summary: 'Corp Rate Not Defined',
            message: 'No active Corp Rate Master entry found for this role / country / ' + currencyCode + '. Please define it before saving.',
            type: 'warning',
            displayMode: 'transient'
          });
        } else {
          if (items[0].cost_per_hr != null) { $page.variables.newRls_corpRate = String(items[0].cost_per_hr); }
        }

        /* Bill rate priority: RC labour line > corp master revenue_rate_per_hr. */
        if (!$page.variables.newRls_billRate) {
          if (rcBillRate != null) {
            $page.variables.newRls_billRate = String(rcBillRate);
          } else if (items.length > 0 && items[0].revenue_rate_per_hr != null) {
            $page.variables.newRls_billRate = String(items[0].revenue_rate_per_hr);
          }
        }
      } catch (err) {
        // Non-blocking — rates can be entered manually if lookup fails
      }
    }
  }

  return onClientRoleSelectedChain;
});
