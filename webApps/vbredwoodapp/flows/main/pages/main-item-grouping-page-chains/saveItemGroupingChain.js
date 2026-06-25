/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveItemGroupingChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var groupingName  = $page.variables.newGroupingRecord.grouping_name;
      var description   = $page.variables.newGroupingRecord.description;
      var effectiveDate = ($page.variables.newGroupingRecord.effective_date || '').substring(0, 10) || null;
      let errMsg;

      if (!groupingName || !groupingName.trim()) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Grouping Name is required.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      var editId       = $page.variables.editingGroupingId;
      var actor        = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
      var allGroupings = $page.variables.allGroupings || [];
      var oldGrouping  = editId ? allGroupings.find(function(g) { return g.grouping_id === editId; }) : null;
      var nameTaken = allGroupings.some(function(g) {
        if (editId && g.grouping_id === editId) return false;
        return (g.grouping_name || '').trim().toLowerCase() === groupingName.trim().toLowerCase();
      });
      if (nameTaken) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Duplicate',
          message: 'Item grouping already exists. Please try a different name.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      try {
        if (editId) {
          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/patchItemGrouping',
            uriParams: { grouping_id: editId },
            body: {
              groupingName: groupingName.trim(),
              description: description ? description.trim() : '',
              effectiveDate: effectiveDate,
              updatedBy: 'VBCS_USER'
            }
          });
          if (!updateResp.ok) {
            errMsg =
              updateResp.body?.detail ||
              updateResp.body?.error ||
              updateResp.body?.message ||
              (typeof updateResp.body === 'string' ? updateResp.body : null) ||
              updateResp.statusText ||
              'API Error';
            throw new Error(errMsg);
          }
        } else {
          var response = await Actions.callRest(context, {
            endpoint: 'oc_masters/createItemGrouping',
            body: {
              groupingName: groupingName.trim(),
              description: description ? description.trim() : '',
              effectiveDate: effectiveDate,
              status: 'Active',
              createdBy: 'VBCS_USER'
            }
          });
          if (!response.ok) {
            errMsg =
              response.body?.detail ||
              response.body?.error ||
              response.body?.message ||
              (typeof response.body === 'string' ? response.body : null) ||
              response.statusText ||
              'API Error';
            throw new Error(errMsg);
          }
        }

        document.getElementById('addGroupingDialog').close();
        $page.variables.newGroupingRecord = { grouping_name: '', description: '', effective_date: null };
        $page.variables.editingGroupingId = null;

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: editId ? 'Item grouping updated successfully.' : 'Item grouping created successfully.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        try {
          await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerAudit',
            body: {
              entityType:  'Item Grouping',
              entityId:    editId || 0,
              entityName:  groupingName.trim(),
              action:      editId ? 'Updated' : 'Created',
              oldValue:    oldGrouping ? 'Name: ' + oldGrouping.grouping_name + (oldGrouping.description ? ' | Desc: ' + oldGrouping.description : '') : null,
              newValue:    'Name: ' + groupingName.trim() + (description ? ' | Desc: ' + description.trim() : ''),
              performedBy: actor
            }
          });
        } catch (e) { console.warn('[audit] Failed to log item grouping save:', e); }
        await Actions.callChain(context, { chain: 'loadItemGroupingPageDataChain' });
      } catch (error) {
        let errMessage =
          error?.message ||
          error?.body?.detail ||
          error?.body?.message ||
          (typeof error?.body === 'string' ? error.body : null) ||
          JSON.stringify(error);
        await Actions.fireNotificationEvent(context, {
          summary: 'ERROR',
          message: errMessage,
          displayMode: 'persist',
          type: 'error',
        });
      }
    }
  }

  return saveItemGroupingChain;
});
