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

      /* Run corp-rates fetch and RC bill-rate lookup in parallel */
      var corpRateResp, rcBillRate = null;
      try {
        var estimationId = $page.variables.estimationId;
        var rcLookupUrl  = 'https://ords-sit.rite.digital/ords/o2c_uat/oc/estimations/' +
                           estimationId + '/rc-bill-rate' +
                           '?role_catalogue_id=' + encodeURIComponent(roleId) +
                           '&country_id='        + encodeURIComponent(countryId);

        var [corpResp, rcResp] = await Promise.all([
          Actions.callRest(context, {
            endpoint:   'oc_estimation/getCorpRates',
            parameters: { roleId: roleId, countryId: countryId }
          }),
          fetch(rcLookupUrl, { credentials: 'include', headers: { 'Accept': 'application/json' } })
            .then(function(r) { return r.ok ? r.json() : null; })
            .catch(function()  { return null; })
        ]);

        corpRateResp = corpResp;

        if (rcResp && rcResp.bill_rate_per_hour != null) {
          rcBillRate = rcResp.bill_rate_per_hour;
        }
      } catch (err) {
        // Non-blocking
      }

      try {
        if (corpRateResp && corpRateResp.ok) {
          var allItems = (corpRateResp.body && corpRateResp.body.items) || [];
          var currencyCode = $page.variables.currencyCode || 'INR';

          /* Filter by estimation currency — same role/country may have INR and USD rows */
          var items = allItems.filter(function(r) {
            return r.currency_code === currencyCode;
          });

          if (items.length === 0) {
            /* No entry for this role/country/currency — warn the user */
            await Actions.fireNotificationEvent(context, {
              summary: 'Corp Rate Not Defined',
              message: 'No active Corp Rate Master entry found for this role / country / ' + currencyCode + '. Please define it before saving.',
              type: 'warning',
              displayMode: 'transient'
            });
          } else {
            var rate = items[0];
            if (rate.cost_per_hr != null) { $page.variables.newRls_corpRate = String(rate.cost_per_hr); }
          }
        }

        /* Bill rate priority: RC labour line > corp master revenue_rate_per_hr.
           Only seed when the field is empty — preserves manually entered rates on edit. */
        if (!$page.variables.newRls_billRate) {
          if (rcBillRate != null) {
            $page.variables.newRls_billRate = String(rcBillRate);
          } else if (corpRateResp && corpRateResp.ok) {
            var allItemsFallback = (corpRateResp.body && corpRateResp.body.items) || [];
            var currFallback     = $page.variables.currencyCode || 'INR';
            var matchFallback    = allItemsFallback.filter(function(r) { return r.currency_code === currFallback; });
            if (matchFallback.length > 0 && matchFallback[0].revenue_rate_per_hr != null) {
              $page.variables.newRls_billRate = String(matchFallback[0].revenue_rate_per_hr);
            }
          }
        }
      } catch (err) {
        // Non-blocking — rates can be entered manually if lookup fails
      }
    }
  }

  return onClientRoleSelectedChain;
});
