/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveCustomerGroupChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      // Inline required validation via the dialog's oj-validation-group.
      if (!$page.functions.checkValidationGroup('groupTracker')) {
        return;
      }

      var groupName = $page.variables.newGroupRecord.group_name || '';
      var nameTrim  = groupName.trim();
      var editId    = $page.variables.editingGroupId;

      // Duplicate name check (client-side, case-insensitive) — surface a clear
      // message instead of the server's raw HTTP 400 unique-constraint error.
      var dup = ($page.variables.allCustomerGroups || []).find(function(g) {
        return g.group_name && g.group_name.trim().toLowerCase() === nameTrim.toLowerCase() &&
               (!editId || g.group_id !== editId);
      });
      if (dup) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Duplicate Group',
          message: 'A customer group named “' + nameTrim + '” already exists. Please use a unique name.',
          type: 'error', displayMode: 'transient'
        });
        return;
      }

      try {
        var actor  = (context.$application && context.$application.variables &&
                      context.$application.variables.currentEmail) || 'VBCS_USER';

        if (editId) {
          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/patchCustomerGroup',
            uriParams: { group_id: editId },
            body: { groupName: groupName.trim(), updatedBy: actor }
          });
          if (!updateResp.ok) throw new Error((updateResp.body && updateResp.body.error) || 'HTTP ' + updateResp.status);

          try {
            await Actions.callRest(context, {
              endpoint: 'oc_masters/createCustomerAudit',
              body: {
                entityType:  'Group',
                entityId:    editId,
                entityName:  groupName.trim(),
                action:      'Updated',
                oldValue:    $page.variables.auditOldRecord.old_value,
                newValue:    'Name: ' + groupName.trim(),
                performedBy: actor
              }
            });
          } catch (e) { console.warn('[audit] Failed to log group update:', e); }

        } else {
          var createResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerGroup',
            body: { groupName: groupName.trim(), status: 'Active', createdBy: actor }
          });
          if (!createResp.ok) throw new Error((createResp.body && createResp.body.error) || 'HTTP ' + createResp.status);
          var newId = createResp.body && createResp.body.groupId;

          try {
            await Actions.callRest(context, {
              endpoint: 'oc_masters/createCustomerAudit',
              body: {
                entityType:  'Group',
                entityId:    newId || 0,
                entityName:  groupName.trim(),
                action:      'Created',
                oldValue:    null,
                newValue:    'Name: ' + groupName.trim(),
                performedBy: actor
              }
            });
          } catch (e) { console.warn('[audit] Failed to log group create:', e); }
        }

        document.getElementById('addGroupDialog').close();
        $page.variables.newGroupRecord = { group_name: '' };
        $page.variables.editingGroupId = null;
        $page.variables.auditOldRecord = { entity_type: '', entity_id: null, entity_name: '', old_value: '' };

        // SL 18: name the group just set up, and persist so it remains visible
        // as the user moves to the next configuration page.
        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Customer group “' + groupName.trim() + '” has been ' +
                   (editId ? 'updated' : 'created') + ' successfully.',
          type: 'confirmation', displayMode: 'persist'
        });

        await Actions.callChain(context, { chain: 'fetchCustomerGroupsChain' });

      } catch (err) {
        var errMsg = err.message || 'Failed to save group.';
        // Group has a single, client-validated field, so a server rejection here
        // (unique constraint, or a bare HTTP 400 with no body) means the name is taken.
        var isDup = errMsg.indexOf('ORA-00001') !== -1 ||
                    errMsg.toLowerCase().indexOf('unique constraint') !== -1 ||
                    errMsg.toLowerCase().indexOf('already exists') !== -1 ||
                    errMsg.indexOf('HTTP 400') !== -1;
        await Actions.fireNotificationEvent(context, {
          summary: isDup ? 'Duplicate Group' : 'Error',
          message: isDup
            ? 'A customer group named “' + nameTrim + '” already exists. Please use a unique name.'
            : errMsg,
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return saveCustomerGroupChain;
});
