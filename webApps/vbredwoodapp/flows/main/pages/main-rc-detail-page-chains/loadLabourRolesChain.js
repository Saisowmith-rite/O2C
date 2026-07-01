/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadLabourRolesChain extends ActionChain {

    /* Loads the Client Role dropdown options for the Volume "Labour Rates" tab
     * from the Role Catalogue (same source the Labor / T&M model uses). */
    async run(context) {
      const { $page } = context;

      if ($page.variables.volumeActiveTab !== 'labourRates') return;

      var clientId = ($page.variables.headerRecord && $page.variables.headerRecord.clientId) || null;
      var clientKey = clientId ? String(clientId) : '';

      // Already loaded for this client — don't refetch on every tab switch.
      // Re-fetch if the client changes (e.g. picked after an unfiltered load).
      var existing = ($page.variables.labourRoleOptionsADP && $page.variables.labourRoleOptionsADP.data) || [];
      if (existing.length > 0 && $page.variables.labourRoleOptionsClientKey === clientKey) return;

      try {
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/listRoleCatalogue',
          queryParams: Object.assign({ status: 'Active' }, clientId ? { client_id: clientId } : {})
        });

        if (resp.ok) {
          var roles = (resp.body && resp.body.items) || [];
          var opts = [];
          roles.forEach(function (r) {
            if (!r.role_id && !r.role_catalogue_id) return;
            var rid   = Number(r.role_catalogue_id || r.role_id);
            var nm    = r.role_name || '';
            var grade = r.band_grade || '';
            var label = nm + (grade ? ' (' + grade + ')' : '');
            opts.push({ item_id: rid, item_name: label });
          });
          opts.sort(function (a, b) { return a.item_name.localeCompare(b.item_name); });
          $page.variables.labourRoleOptionsADP.data = opts;
          $page.variables.labourRoleOptionsClientKey = clientKey;
        }
      } catch (e) {
        // Non-fatal — the dropdown stays empty if the catalogue can't be loaded
      }
    }
  }

  return loadLabourRolesChain;
});
