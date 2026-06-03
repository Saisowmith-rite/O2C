/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class toggleGroupStatusChain extends ActionChain {

    async run(context, { groupId, currentStatus } = {}) {
      const { $page } = context;

      if (!groupId) return;

      var newStatus = (currentStatus === 'Active') ? 'Inactive' : 'Active';
      var actor     = (context.$application && context.$application.variables &&
                       context.$application.variables.currentEmail) || 'VBCS_USER';

      var groups    = $page.variables.allCustomerGroups || [];
      var groupRow  = groups.find(function(g) { return g.group_id === groupId; });
      var groupName = groupRow ? groupRow.group_name : String(groupId);

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_masters/patchCustomerGroup',
          uriParams: { group_id: groupId },
          body: { status: newStatus, updatedBy: actor }
        });

        if (!response.ok) throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);

        try {
          await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerAudit',
            body: {
              entityType:  'Group',
              entityId:    groupId,
              entityName:  groupName,
              action:      'Status Changed',
              oldValue:    currentStatus,
              newValue:    newStatus,
              performedBy: actor
            }
          });
        } catch (e) { console.warn('[audit] Failed to log group status toggle:', e); }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Group status changed to ' + newStatus + '.',
          type: 'confirmation', displayMode: 'transient'
        });

        var idx = groups.findIndex(function(g) { return g.group_id === groupId; });
        if (idx !== -1) { groups[idx].status = newStatus; }
        var updated = groups.slice();
        $page.variables.allCustomerGroups = updated;
        $page.variables.customerGroupsADP.data = updated;

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error', message: err.message || 'Failed to toggle group status.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return toggleGroupStatusChain;
});
