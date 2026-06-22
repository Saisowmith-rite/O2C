/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveCustomerGroupChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var groupName = $page.variables.newGroupRecord.group_name;

      if (!groupName || !groupName.trim()) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Group Name is required.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      try {
        var editId = $page.variables.editingGroupId;
        var actor  = (context.$application && context.$application.variables &&
                      context.$application.variables.currentEmail) || 'VBCS_USER';

        if (editId) {
          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/patchCustomerGroup',
            uriParams: { group_id: editId },
            body: { groupName: groupName.trim(), updatedBy: actor }
          });
          if (!updateResp.ok) throw new Error((updateResp.body && updateResp.body.error) || 'HTTP ' + updateResp.status);

          // Audit: Updated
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

          // Audit: Created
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
        await Actions.callChain(context, { chain: 'fetchCustomerAuditChain' });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error', message: err.message || 'Failed to save group.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return saveCustomerGroupChain;
});
