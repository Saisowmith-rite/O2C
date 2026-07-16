/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteCorpRoleChain extends ActionChain {

    async run(context, { roleId } = {}) {
      const { $page } = context;

      if (!roleId) return;

      var actor = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
      var roleRow = ($page.variables.allCorpRoles || []).find(function(r) { return r.role_id === roleId; });
      var roleLabel = roleRow ? roleRow.role_name : String(roleId);

      try {
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_corp_master/deleteCorpRole',
          uriParams: { role_id: roleId }
        });

        if (resp.ok || resp.status === 200) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Role Deleted',
            message: 'Corporate role deleted successfully.',
            type: 'confirmation', displayMode: 'transient'
          });

          try {
            await Actions.callRest(context, {
              endpoint: 'oc_masters/createCustomerAudit',
              body: {
                entityType:  'Role',
                entityId:    roleId,
                entityName:  roleLabel,
                action:      'Deleted',
                oldValue:    roleRow ? 'Name: ' + roleRow.role_name + ' | Grade: ' + roleRow.grade + ' | Skills: ' + roleRow.skills : null,
                newValue:    null,
                performedBy: actor
              }
            });
          } catch (e) { console.warn('[audit] Failed to log role delete:', e); }

          await Actions.callChain(context, { chain: 'fetchCorpRolesChain' });
        } else {
          var body = resp.body || {};
          var msg = body.error || body.message || 'HTTP ' + resp.status;
          if (resp.status === 409) {
            msg = body.error || 'Cannot delete: role has associated rate records. Remove rates first.';
          }
          await Actions.fireNotificationEvent(context, {
            summary: 'Delete Failed',
            message: msg,
            type: 'error', displayMode: 'transient'
          });
        }
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to delete corporate role.',
          type: 'error', displayMode: 'transient'
        });
      } finally {
        $page.variables.pendingDeleteRoleId = null;
        $page.variables.pendingDeleteRoleName = '';
      }
    }
  }

  return deleteCorpRoleChain;
});
