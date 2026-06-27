/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class onClientRoleSelectedChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      /* newRls_clientRole is now a free-text role_name from the rate card's
         labour lines (e.g. "Scrum master"), not a numeric corp role ID. */
      var roleName  = $page.variables.newRls_clientRole;
      var countryId = $page.variables.newRls_country;

      if (!roleName || !countryId) return;

      /* Look up the bill rate from the RC labour line by role_name + country. */
      try {
        var ORDS_BASE    = 'https://ords-sit.rite.digital/ords/o2c_uat';
        var estimationId = $page.variables.estimationId;

        var rcLookupUrl = ORDS_BASE + '/oc/estimations/' +
                          estimationId + '/rc-bill-rate' +
                          '?role_name='  + encodeURIComponent(roleName) +
                          '&country_id=' + encodeURIComponent(countryId);

        var rcResp = await fetch(rcLookupUrl, { credentials: 'include', headers: { 'Accept': 'application/json' } })
          .then(function(r) { return r.ok ? r.json() : null; })
          .catch(function()  { return null; });

        if (rcResp && rcResp.bill_rate_per_hour != null && !$page.variables.newRls_billRate) {
          $page.variables.newRls_billRate = String(rcResp.bill_rate_per_hour);
        }
      } catch (err) {
        // Non-blocking — bill rate can be entered manually
      }
    }
  }

  return onClientRoleSelectedChain;
});
