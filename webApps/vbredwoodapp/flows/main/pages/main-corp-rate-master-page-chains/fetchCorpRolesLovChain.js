/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCorpRolesLovChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        const resp = await Actions.callRest(context, {
          endpoint: 'oc_corp_master/listCorpRoles',
          parameters: { p_status: 'Active' }
        });

        if (resp.ok) {
          var roles = resp.body.items || [];
          var rolesMap = {};
          var lovData = roles.map(function(r) {
            rolesMap[r.role_id] = { grade: r.grade, role_name: r.role_name };
            return { value: r.role_id, label: r.role_name + ' (' + r.grade + ')' };
          });
          $page.variables.corpRolesLovADP.data = lovData;
          $page.variables.corpRolesMap = rolesMap;
        }
      } catch (err) {
        if (err.name !== 'AbortError') {
          await Actions.fireNotificationEvent(context, {
            summary: 'Warning',
            message: 'Could not load roles list: ' + (err.message || 'Unknown error'),
            type: 'warning', displayMode: 'transient'
          });
        }
      }
    }
  }

  return fetchCorpRolesLovChain;
});
