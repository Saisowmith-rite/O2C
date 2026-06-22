/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  function _saveError(resp) {
    if (resp.status === 400) {
      return 'Customer name or code already exists. Please try a different name or code.';
    }
    var b = resp.body;
    return (b && (b.error || b.message || b.detail)) || ('HTTP ' + resp.status);
  }

  class saveCustomerChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var groupId          = $page.variables.newCustomerRecord.group_id;
      var customerName     = $page.variables.newCustomerRecord.customer_name;
      var customerCode     = ($page.variables.newCustomerRecord.customer_code || '').trim().toUpperCase();
      var effectiveDate    = ($page.variables.newCustomerRecord.effective_date    || '').substring(0, 10) || null;
      var effectiveEndDate = ($page.variables.newCustomerRecord.effective_end_date || '').substring(0, 10) || null;

      if (!groupId || !customerName || !customerName.trim() || !customerCode) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Group, Customer Name, and Customer Code are required.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      try {
        var editId   = $page.variables.editingCustomerId;
        var actor    = (context.$application && context.$application.variables &&
                        context.$application.variables.currentEmail) || 'VBCS_USER';
        var groups   = $page.variables.allCustomerGroups || [];
        var grpRow   = groups.find(function(g) { return g.group_id === groupId; });
        var grpName  = grpRow ? grpRow.group_name : String(groupId);
        var newValue = 'Name: ' + customerName.trim() + ' | Code: ' + customerCode + ' | Group: ' + grpName;

        if (editId) {
          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/patchCustomer',
            uriParams: { customer_id: editId },
            body: { groupId: groupId, customerName: customerName.trim(), customerCode: customerCode, effectiveDate: effectiveDate, effectiveEndDate: effectiveEndDate, updatedBy: actor }
          });
          if (!updateResp.ok) throw new Error(_saveError(updateResp));

          try {
            await Actions.callRest(context, {
              endpoint: 'oc_masters/createCustomerAudit',
              body: {
                entityType:  'Customer',
                entityId:    editId,
                entityName:  customerName.trim(),
                action:      'Updated',
                oldValue:    $page.variables.auditOldRecord.old_value,
                newValue:    newValue,
                performedBy: actor
              }
            });
          } catch (e) { console.warn('[audit] Failed to log customer update:', e); }

        } else {
          var createResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomer',
            body: { groupId: groupId, customerName: customerName.trim(), customerCode: customerCode, effectiveDate: effectiveDate, effectiveEndDate: effectiveEndDate, status: 'Active', createdBy: actor }
          });
          if (!createResp.ok) throw new Error(_saveError(createResp));
          var _rb = createResp.body;
          if (typeof _rb === 'string') { try { _rb = JSON.parse(_rb); } catch(e) { _rb = {}; } }
          var newId = _rb && _rb.customerId;

          try {
            await Actions.callRest(context, {
              endpoint: 'oc_masters/createCustomerAudit',
              body: {
                entityType:  'Customer',
                entityId:    newId || 0,
                entityName:  customerName.trim(),
                action:      'Created',
                oldValue:    null,
                newValue:    newValue,
                performedBy: actor
              }
            });
          } catch (e) { console.warn('[audit] Failed to log customer create:', e); }
        }

        document.getElementById('addCustomerDialog').close();
        $page.variables.newCustomerRecord = { group_id: null, customer_name: '', customer_code: '', effective_date: null, effective_end_date: null };
        $page.variables.editingCustomerId = null;
        $page.variables.auditOldRecord    = { entity_type: '', entity_id: null, entity_name: '', old_value: '' };

        // SL 18: surface the exact values just set up so the user can follow the
        // data definitions while traversing to the next page (persist until dismissed).
        var apptFmt = context.$application && context.$application.variables && context.$application.variables.appDateFormat;
        var effDisp = (effectiveDate && $page.functions && $page.functions.formatDateForDisplay)
          ? $page.functions.formatDateForDisplay(effectiveDate, apptFmt)
          : (effectiveDate || '');
        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Customer “' + customerName.trim() + '” (Code: ' + customerCode + ') has been ' +
                   (editId ? 'updated' : 'created') + ' successfully under group “' + grpName + '”' +
                   (effDisp ? ', effective ' + effDisp : '') + '.',
          type: 'confirmation', displayMode: 'persist'
        });

        await Actions.callChain(context, { chain: 'fetchCustomersChain' });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error', message: err.message || 'Failed to save customer.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return saveCustomerChain;
});
