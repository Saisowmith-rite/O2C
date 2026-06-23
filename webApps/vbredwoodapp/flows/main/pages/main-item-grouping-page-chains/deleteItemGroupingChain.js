/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteItemGroupingChain extends ActionChain {

    async run(context, { groupingId } = {}) {
      const { $page } = context;

      if (!groupingId) return;

      var actor    = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
      var row      = ($page.variables.allGroupings || []).find(function(g) { return g.grouping_id === groupingId; });
      var label    = row ? row.grouping_name : String(groupingId);

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/deleteItemGrouping',
          uriParams: { grouping_id: groupingId }
        });

        if (response.ok || response.status === 204) {
          try {
            await Actions.callRest(context, {
              endpoint: 'oc_masters/createCustomerAudit',
              body: {
                entityType:  'Item Grouping',
                entityId:    groupingId,
                entityName:  label,
                action:      'Deleted',
                oldValue:    row ? 'Name: ' + row.grouping_name + (row.description ? ' | Desc: ' + row.description : '') : null,
                newValue:    null,
                performedBy: actor
              }
            });
          } catch (e) { console.warn('[audit] Failed to log item grouping delete:', e); }

          await Actions.fireNotificationEvent(context, {
            summary: 'Success',
            message: 'Item grouping deleted.',
            type: 'confirmation',
            displayMode: 'transient'
          });

          await Actions.callChain(context, { chain: 'loadItemGroupingPageDataChain' });
        } else {
          var msg = (response.body && (response.body.error || response.body.detail || response.body.message)) ||
                    ('Failed to delete item grouping: ' + response.statusText);
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: msg,
            type: 'error',
            displayMode: 'persist'
          });
        }
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to delete item grouping.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return deleteItemGroupingChain;
});
