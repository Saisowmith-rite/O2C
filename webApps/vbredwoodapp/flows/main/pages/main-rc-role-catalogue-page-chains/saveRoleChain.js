/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveRoleChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      if (!($page.variables.newRoleName || '').trim()) {
        $page.variables.dialogError = 'Role Name is required.';
        return;
      }
      if (!($page.variables.newRoleClientName || '').trim()) {
        $page.variables.dialogError = 'Client is required.';
        return;
      }

      var editId = $page.variables.editingRoleId;

      var newNameLower       = ($page.variables.newRoleName || '').trim().toLowerCase();
      var newClientNameLower = ($page.variables.newRoleClientName || '').trim().toLowerCase();
      var isDuplicate = ($page.variables.allRoles || []).some(function(r) {
        if (editId && r.role_id === editId) { return false; }
        return (r.role_name   || '').trim().toLowerCase() === newNameLower &&
               (r.client_name || '').trim().toLowerCase() === newClientNameLower;
      });
      if (isDuplicate) {
        $page.variables.dialogError = 'A role with this name already exists for the selected client.';
        return;
      }

      $page.variables.dialogError = '';

      try {
        if (editId) {
          var updatePayload = {
            role_name:  $page.variables.newRoleName.trim(),
            status:     $page.variables.newRoleStatus || 'Active',
            updated_by: (context.$application && context.$application.variables &&
                         context.$application.variables.currentEmail) || 'VBCS_USER'
          };

          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_ratecard/updateRole',
            uriParams: { role_id: editId },
            body: updatePayload
          });

          if (!updateResp.ok) {
            throw new Error((updateResp.body && updateResp.body.error) || 'HTTP ' + updateResp.status);
          }

        } else {
          var resolvedClientId = $page.variables.newRoleClientId || $page.variables.clientId;
          if (!resolvedClientId) {
            $page.variables.dialogError = 'Client is required. Please choose a client.';
            return;
          }

          var createPayload = {
            role_name:   $page.variables.newRoleName.trim(),
            client_id:   resolvedClientId,
            client_name: $page.variables.newRoleClientName || '',
            status:      $page.variables.newRoleStatus || 'Active'
          };

          var createResp = await Actions.callRest(context, {
            endpoint: 'oc_ratecard/createRole',
            body: createPayload
          });

          if (!createResp.ok) {
            throw new Error((createResp.body && createResp.body.error) || 'HTTP ' + createResp.status);
          }
        }

        document.getElementById('addRoleDialog').close();
        $page.variables.editingRoleId = null;

        await Actions.callChain(context, { chain: 'loadRoleCatalogueChain' });

        await Actions.fireNotificationEvent(context, {
          summary: editId ? 'Role Updated' : 'Role Added',
          message: editId
            ? 'Role "' + $page.variables.newRoleName.trim() + '" updated successfully.'
            : 'Role "' + $page.variables.newRoleName.trim() + '" added to the catalogue.',
          type: 'confirmation',
          displayMode: 'transient'
        });

      } catch (err) {
        $page.variables.dialogError = err.message || 'Failed to save role.';
      }
    }
  }

  return saveRoleChain;
});
