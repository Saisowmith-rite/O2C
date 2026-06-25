/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class toggleItemGroupingStatusChain extends ActionChain {

    async run(context, { groupingId, currentStatus } = {}) {
      const { $page } = context;

      if (!groupingId) return;

      var newStatus = (currentStatus === 'Active') ? 'Inactive' : 'Active';
      var actor     = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
      var row       = ($page.variables.allGroupings || []).find(function(g) { return g.grouping_id === groupingId; });
      var label     = row ? row.grouping_name : String(groupingId);

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_masters/patchItemGrouping',
          uriParams: { grouping_id: groupingId },
          body: { status: newStatus }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Item grouping status changed to ' + newStatus + '.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        try {
          await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerAudit',
            body: {
              entityType:  'Item Grouping',
              entityId:    groupingId,
              entityName:  label,
              action:      'Status Changed',
              oldValue:    currentStatus,
              newValue:    newStatus,
              performedBy: actor
            }
          });
        } catch (e) { console.warn('[audit] Failed to log item grouping status toggle:', e); }

        var groupings = $page.variables.allGroupings || [];
        var idx = groupings.findIndex(function(g) { return g.grouping_id === groupingId; });
        if (idx !== -1) { groupings[idx].status = newStatus; }
        var updated = groupings.slice();
        $page.variables.allGroupings = updated;
        $page.variables.groupingsADP.data = updated;
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to toggle item grouping status.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return toggleItemGroupingStatusChain;
});
