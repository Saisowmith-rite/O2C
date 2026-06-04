/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteRoleChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var roleId   = $page.variables.pendingDeleteRoleId;
      var roleName = $page.variables.pendingDeleteRoleName;

      if (!roleId) return;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/deleteRole',
          uriParams: { role_id: roleId }
        });

        if (!response.ok) {
          var b = response.body;
          var raw = (b && (b.error || b.message || b.detail)) || '';
          var errMsg = (response.status === 400 || raw.toLowerCase().indexOf('child') !== -1 || raw.toLowerCase().indexOf('constraint') !== -1)
            ? 'Client role cannot be deleted as it is associated with existing rate card records.'
            : (raw || 'HTTP ' + response.status);
          $page.variables.deleteError = errMsg;
          return;
        }

        document.getElementById('confirmDeleteRoleDialog').close();
        $page.variables.pendingDeleteRoleId   = null;
        $page.variables.pendingDeleteRoleName = '';
        $page.variables.deleteError           = '';

        await Actions.callChain(context, { chain: 'loadRoleCatalogueChain' });

        await Actions.fireNotificationEvent(context, {
          summary: 'Role Deleted',
          message: 'Role "' + roleName + '" has been deleted.',
          type: 'confirmation',
          displayMode: 'transient'
        });

      } catch (err) {
        $page.variables.deleteError = err.message || 'Failed to delete role.';
      }
    }
  }

  return deleteRoleChain;
});
