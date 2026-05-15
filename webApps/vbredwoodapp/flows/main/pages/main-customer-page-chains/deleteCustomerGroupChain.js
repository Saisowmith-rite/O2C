/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteCustomerGroupChain extends ActionChain {

    async run(context, { groupId } = {}) {
      const { $page } = context;

      if (!groupId) return;

      var actor    = (context.$application && context.$application.variables &&
                      context.$application.variables.currentEmail) || 'VBCS_USER';
      var groups   = $page.variables.allCustomerGroups || [];
      var grpRow   = groups.find(function(g) { return g.group_id === groupId; });
      var grpName  = grpRow ? grpRow.group_name : String(groupId);
      var oldValue = grpRow ? 'Name: ' + grpRow.group_name + ' | Status: ' + grpRow.status : String(groupId);

      var children = ($page.variables.allCustomers || []).filter(function(c) { return Number(c.group_id) === Number(groupId); });
      if (children.length > 0) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Cannot Delete',
          message: 'This group has ' + children.length + ' customer(s) assigned to it. Remove or reassign all customers before deleting the group.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/deleteCustomerGroup',
          uriParams: { group_id: groupId }
        });

        if (response.ok || response.status === 204) {

          // Audit: Deleted
          try {
            await Actions.callRest(context, {
              endpoint: 'oc_masters/createCustomerAudit',
              body: {
                entityType:  'Group',
                entityId:    groupId,
                entityName:  grpName,
                action:      'Deleted',
                oldValue:    oldValue,
                newValue:    null,
                performedBy: actor
              }
            });
          } catch (e) { console.warn('[audit] Failed to log group delete:', e); }

          await Actions.fireNotificationEvent(context, {
            summary: 'Success', message: 'Customer group deleted.',
            type: 'confirmation', displayMode: 'transient'
          });

          await Actions.callChain(context, { chain: 'fetchCustomerGroupsChain' });
          await Actions.callChain(context, { chain: 'fetchCustomersChain' });
          await Actions.callChain(context, { chain: 'fetchCustomerAuditChain' });

        } else {
          var errMsg = 'Failed to delete group.';
          try {
            var errBody = await response.json();
            var bodyText = (errBody.message || errBody.error || '').toLowerCase();
            if (bodyText.indexOf('child record found') !== -1 || bodyText.indexOf('ora-02292') !== -1) {
              errMsg = 'Cannot delete: this group has customers assigned to it. Remove or reassign all customers first.';
            } else if (errBody.message) {
              errMsg = errBody.message;
            }
          } catch (e) { /* ignore parse error, use default message */ }
          await Actions.fireNotificationEvent(context, {
            summary: 'Cannot Delete', message: errMsg,
            type: 'warning', displayMode: 'transient'
          });
        }
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error', message: err.message || 'Failed to delete customer group.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return deleteCustomerGroupChain;
});
