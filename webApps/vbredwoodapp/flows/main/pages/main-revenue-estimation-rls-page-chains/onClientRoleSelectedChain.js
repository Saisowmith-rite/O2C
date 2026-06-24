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

      try {
        var response = await Actions.callRest(context, {
          endpoint:   'oc_estimation/getCorpRates',
          parameters: { roleId: roleId, countryId: countryId }
        });

        if (response.ok) {
          var allItems = (response.body && response.body.items) || [];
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
            if (rate.cost_per_hr         != null) { $page.variables.newRls_corpRate = String(rate.cost_per_hr); }
            /* Only seed bill rate when the field is empty — preserves T&M rate-card rate on edit */
            if (rate.revenue_rate_per_hr != null && !$page.variables.newRls_billRate) {
              $page.variables.newRls_billRate = String(rate.revenue_rate_per_hr);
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
