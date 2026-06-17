/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteCorpRoleChain extends ActionChain {

    async run(context, { roleId } = {}) {
      const { $page } = context;

      if (!roleId) return;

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
