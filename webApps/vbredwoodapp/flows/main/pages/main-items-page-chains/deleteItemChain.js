/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteItemChain extends ActionChain {

    async run(context, { itemId } = {}) {
      const { $page } = context;

      if (!itemId) return;

      var actor    = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
      var itemRow  = ($page.variables.allItems || []).find(function(i) { return i.item_id === itemId; });
      var itemLabel = itemRow ? itemRow.item_name : String(itemId);

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/deleteCatalogueItem',
          uriParams: { item_id: itemId }
        });

        if (response.ok || response.status === 204) {
          try {
            await Actions.callRest(context, {
              endpoint: 'oc_masters/createCustomerAudit',
              body: {
                entityType:  'Item',
                entityId:    itemId,
                entityName:  itemLabel,
                action:      'Deleted',
                oldValue:    itemRow ? 'Name: ' + itemRow.item_name + (itemRow.description ? ' | Desc: ' + itemRow.description : '') : null,
                newValue:    null,
                performedBy: actor
              }
            });
          } catch (e) { console.warn('[audit] Failed to log item delete:', e); }

          await Actions.fireNotificationEvent(context, {
            summary: 'Success',
            message: 'Item deleted.',
            type: 'confirmation',
            displayMode: 'transient'
          });

          await Actions.callChain(context, { chain: 'loadItemsPageDataChain' });
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to delete item: ' + response.statusText,
            type: 'error',
            displayMode: 'transient'
          });
        }
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to delete item.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return deleteItemChain;
});
