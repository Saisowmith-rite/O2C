/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class onClientRoleSelectedChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var clientRole  = $page.variables.newRls_clientRole;
      var countryId   = $page.variables.newRls_country;

      /* --- Bill Rate: look up from RC labour line by client role name + country ---
         Skip entirely for Non-Billable resources — onBillingStatusChangedChain already
         forces the bill rate to 0, and this lookup would otherwise silently overwrite
         that 0 with the RC rate whenever Client Role/Country changes afterward. */
      if (clientRole && countryId && $page.variables.newRls_billingStatus !== 'Non-Billable') {
        try {
          var ORDS_BASE    = 'https://ords-sit.rite.digital/ords/o2c_dev';
          var estimationId = $page.variables.estimationId;
          /* clientRole may be a role_name string or numeric id — pass as-is;
             the endpoint searches by role_name or role_catalogue_id. */
          /* Pass role_catalogue_id (numeric) so the endpoint's fallback resolves
             the role name from oc_corp_role_master before querying RC labour lines. */
          var rcLookupUrl = ORDS_BASE + '/oc/estimations/' +
                            estimationId + '/rc-bill-rate' +
                            '?role_catalogue_id=' + encodeURIComponent(clientRole) +
                            '&country_id='        + encodeURIComponent(countryId);

          var rcResp = await fetch(rcLookupUrl, { credentials: 'include', headers: { 'Accept': 'application/json' } })
            .then(function(r) { return r.ok ? r.json() : null; })
            .catch(function()  { return null; });

          if (rcResp && rcResp.bill_rate_per_hour != null) {
            $page.variables.newRls_billRate = String(Math.round(rcResp.bill_rate_per_hour * 100) / 100);
          }
        } catch (err) {
          // Non-blocking
        }
      }

      /* --- Corp Rate: resolve via resolveCorpRateChain (role + grade + country,
         preferring the Rate Card's currency, converting or warning otherwise) --- */
      await Actions.callChain(context, { chain: 'resolveCorpRateChain' });
    }
  }

  return onClientRoleSelectedChain;
});
