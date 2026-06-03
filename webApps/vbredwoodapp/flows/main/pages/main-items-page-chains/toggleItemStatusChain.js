/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class toggleItemStatusChain extends ActionChain {

    async run(context, { itemId, currentStatus } = {}) {
      const { $page } = context;

      if (!itemId) return;

      var newStatus  = (currentStatus === 'Active') ? 'Inactive' : 'Active';
      var actor      = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
      var itemRow    = ($page.variables.allItems || []).find(function(i) { return i.item_id === itemId; });
      var itemLabel  = itemRow ? itemRow.item_name : String(itemId);

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_masters/patchCatalogueItem',
          uriParams: { item_id: itemId },
          body: { status: newStatus }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Item status changed to ' + newStatus + '.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        try {
          await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerAudit',
            body: {
              entityType:  'Item',
              entityId:    itemId,
              entityName:  itemLabel,
              action:      'Status Changed',
              oldValue:    currentStatus,
              newValue:    newStatus,
              performedBy: actor
            }
          });
        } catch (e) { console.warn('[audit] Failed to log item status toggle:', e); }

        var items = $page.variables.allItems || [];
        var idx = items.findIndex(function(i) { return i.item_id === itemId; });
        if (idx !== -1) { items[idx].status = newStatus; }
        var updated = items.slice();
        $page.variables.allItems = updated;
        $page.variables.itemsADP.data = updated;
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to toggle item status.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return toggleItemStatusChain;
});
