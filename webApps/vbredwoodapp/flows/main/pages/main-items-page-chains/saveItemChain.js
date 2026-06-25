/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveItemChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var itemName      = $page.variables.newItemRecord.item_name;
      var description   = $page.variables.newItemRecord.description;
      var groupingId    = $page.variables.newItemRecord.item_grouping_id;
      var unitId        = $page.variables.newItemRecord.unit_id;
      var effectiveDate = ($page.variables.newItemRecord.effective_date || '').substring(0, 10) || null;

      if (!itemName || !itemName.trim()) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Item Name is required.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      if (groupingId === null || groupingId === undefined || groupingId === '') {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Item Grouping is required.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      if (unitId === null || unitId === undefined || unitId === '') {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Unit is required.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      var editId  = $page.variables.editingItemId;
      var actor   = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
      var allItems = $page.variables.allItems || [];
      var oldItem = editId ? allItems.find(function(i) { return i.item_id === editId; }) : null;
      var nameTaken = allItems.some(function(i) {
        if (editId && i.item_id === editId) return false;
        return (i.item_name || '').trim().toLowerCase() === itemName.trim().toLowerCase();
      });
      if (nameTaken) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Duplicate',
          message: 'Item already exists. Please try a different name.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      function _itemError(resp) {
        var b = resp.body;
        var msg = (b && (b.error || b.message || b.detail)) || '';
        if (msg.indexOf('ORA-00001') !== -1 || msg.indexOf('unique constraint') !== -1 || msg.indexOf('UK_OC_ITEM') !== -1) {
          return 'Item already exists. Please try a different name.';
        }
        return msg || 'HTTP ' + resp.status;
      }

      try {
        if (editId) {
          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/patchCatalogueItem',
            uriParams: { item_id: editId },
            body: {
              itemName: itemName.trim(),
              description: description ? description.trim() : '',
              itemGroupingId: groupingId,
              unitId: unitId,
              effectiveDate: effectiveDate,
              updatedBy: 'VBCS_USER'
            }
          });
          if (!updateResp.ok) throw new Error(_itemError(updateResp));
        } else {
          var response = await Actions.callRest(context, {
            endpoint: 'oc_masters/createCatalogueItem',
            body: {
              itemName: itemName.trim(),
              description: description ? description.trim() : '',
              itemGroupingId: groupingId,
              unitId: unitId,
              effectiveDate: effectiveDate,
              status: 'Active',
              createdBy: 'VBCS_USER'
            }
          });
          if (!response.ok) throw new Error(_itemError(response));
        }

        document.getElementById('addItemDialog').close();
        $page.variables.newItemRecord = { item_name: '', description: '', effective_date: null };
        $page.variables.editingItemId = null;

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: editId ? 'Item updated successfully.' : 'Item created successfully.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        try {
          await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerAudit',
            body: {
              entityType:  'Item',
              entityId:    editId || 0,
              entityName:  itemName.trim(),
              action:      editId ? 'Updated' : 'Created',
              oldValue:    oldItem ? 'Name: ' + oldItem.item_name + (oldItem.description ? ' | Desc: ' + oldItem.description : '') : null,
              newValue:    'Name: ' + itemName.trim() + (description ? ' | Desc: ' + description.trim() : ''),
              performedBy: actor
            }
          });
        } catch (e) { console.warn('[audit] Failed to log item save:', e); }
        await Actions.callChain(context, { chain: 'loadItemsPageDataChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to save item.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return saveItemChain;
});
