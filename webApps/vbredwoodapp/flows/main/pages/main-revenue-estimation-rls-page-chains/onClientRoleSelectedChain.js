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
          var items = (response.body && response.body.items) || [];
          if (items.length > 0) {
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
