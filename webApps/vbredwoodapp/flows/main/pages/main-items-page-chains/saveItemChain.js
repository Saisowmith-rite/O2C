/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveItemChain extends ActionChain {

    async run(context) {
      const { $page } = context;

    let  errMsg ;

      var itemName      = $page.variables.newItemRecord.item_name;
      var description   = $page.variables.newItemRecord.description;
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

      try {
        var editId = $page.variables.editingItemId;

        if (editId) {
          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/patchCatalogueItem',
            uriParams: { item_id: editId },
            body: {
              itemName: itemName.trim(),
              description: description ? description.trim() : '',
              effectiveDate: effectiveDate,
              updatedBy: 'VBCS_USER'
            }
          });

          if (!updateResp.ok) {

            // throw new Error((updateResp.body && updateResp.body.error) || 'HTTP ' + updateResp.status);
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
            endpoint: 'oc_masters/createCatalogueItem',
            body: {
              itemName: itemName.trim(),
              description: description ? description.trim() : '',
              effectiveDate: effectiveDate,
              status: 'Active',
              createdBy: 'VBCS_USER'
            }
          });

          if (!response.ok) {
            // throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);

             errMsg =
    response.body?.detail ||
    response.body?.message ||
    (typeof response.body === 'string' ? response.body : null) ||
    response.statusText ||
    'API Error ';
 
  throw new Error(errMsg);
          }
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

        await Actions.callChain(context, { chain: 'loadItemsPageDataChain' });
      }
      //  catch (err) {
      //   await Actions.fireNotificationEvent(context, {
      //     summary: 'Error',
      //     message: err.message || 'Failed to save item.',
      //     type: 'error',
      //     displayMode: 'transient'
      //   });
      // }

      catch (error) {
        let errMessage =
  error?.message ||
  error?.body?.detail ||
  error?.body?.message ||
  (typeof error?.body === 'string' ? error.body : null) ||
  JSON.stringify(error);

   await Actions.fireNotificationEvent(context, {
          displayMode: 'persist',
          type: 'error',
          summary: 'ERROR',
          message: errMessage,
        });
      }
    }
  }

  return saveItemChain;
});
