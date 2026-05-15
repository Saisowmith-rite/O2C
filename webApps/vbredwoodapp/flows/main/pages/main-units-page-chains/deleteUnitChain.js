/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteUnitChain extends ActionChain {

    async run(context, { unitId } = {}) {
      const { $page } = context;

      if (!unitId) return;

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/deleteCatalogueUnit',
          uriParams: { unit_id: unitId }
        });

        if (response.ok || response.status === 204) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Success',
            message: 'Unit deleted.',
            type: 'confirmation',
            displayMode: 'transient'
          });

          await Actions.callChain(context, { chain: 'loadUnitsPageDataChain' });
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to delete unit: ' + response.statusText,
            type: 'error',
            displayMode: 'transient'
          });
        }
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to delete unit.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return deleteUnitChain;
});
