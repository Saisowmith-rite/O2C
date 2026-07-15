/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class onClientRoleSelectedChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var clientRole  = $page.variables.newRls_clientRole;
      var countryId   = $page.variables.newRls_country;
      var staffedName = $page.variables.newRls_roleName;
      var staffedGrade = $page.variables.newRls_grade;

      /* --- Bill Rate: look up from RC labour line by client role name + country --- */
      if (clientRole && countryId) {
        try {
          var ORDS_BASE    = 'https://ords-sit.rite.digital/ords/o2c_uat';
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

      /* --- Corp Rate: look up from corpRateMasterRaw by staffed role + grade + country ---
         Only overwrite if not already set (e.g. edit mode pre-populates it). */
      if (staffedName && countryId && !$page.variables.newRls_corpRate) {
        var corpRows = $page.variables.corpRateMasterRaw || [];
        var matched  = null;
        for (var i = 0; i < corpRows.length; i++) {
          var r = corpRows[i];
          if (r.role_name === staffedName && r.country_id == countryId) {
            if (!staffedGrade || r.grade === staffedGrade) { matched = r; break; }
            if (!matched) matched = r; // fallback: role+country without grade
          }
        }
        if (matched && matched.cost_per_hr != null) {
          $page.variables.newRls_corpRate = String(matched.cost_per_hr);
        }
      }
    }
  }

  return onClientRoleSelectedChain;
});
