/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveUnitChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var unitName      = $page.variables.newUnitRecord.unit_name;
      var description   = $page.variables.newUnitRecord.description;
      var effectiveDate = ($page.variables.newUnitRecord.effective_date || '').substring(0, 10) || null;
      let errMsg;

      if (!unitName || !unitName.trim()) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Unit Name is required.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      try {
        var editId = $page.variables.editingUnitId;

        if (editId) {
          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/patchCatalogueUnit',
            uriParams: { unit_id: editId },
            body: {
              unitName: unitName.trim(),
              description: description ? description.trim() : '',
              effectiveDate: effectiveDate,
              updatedBy: 'VBCS_USER'
            }
          });

if (!updateResp.ok) {
 
  errMsg =
    updateResp.body?.detail ||
    updateResp.body?.message ||
    (typeof updateResp.body === 'string' ? updateResp.body : null) ||
    updateResp.statusText ||
    'API Error';
 
  throw new Error(errMsg);
 
}
 
        } else {
          var response = await Actions.callRest(context, {
            endpoint: 'oc_masters/createCatalogueUnit',
            body: {
              unitName: unitName.trim(),
              description: description ? description.trim() : '',
              effectiveDate: effectiveDate,
              status: 'Active',
              createdBy: 'VBCS_USER'
            }
          });

if (!response.ok) {
 
  errMsg =
    response.body?.detail ||
    response.body?.message ||
    (typeof response.body === 'string' ? response.body : null) ||
    response.statusText ||
    'API Error';
 
  throw new Error(errMsg);
 
}
 
        }

        document.getElementById('addUnitDialog').close();
        $page.variables.newUnitRecord = { unit_name: '', description: '', effective_date: null };
        $page.variables.editingUnitId = null;

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: editId ? 'Unit updated successfully.' : 'Unit created successfully.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'loadUnitsPageDataChain' });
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

  return saveUnitChain;
});
