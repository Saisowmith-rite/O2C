/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteConversionFactorChain extends ActionChain {

    async run(context, { conversionId } = {}) {
      const { $page } = context;

      if (!conversionId) return;

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/deleteConversionFactor',
          uriParams: { conversion_id: conversionId }
        });

        if (response.ok || response.status === 204) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Success',
            message: 'Conversion factor deleted.',
            type: 'confirmation',
            displayMode: 'transient'
          });

          await Actions.callChain(context, { chain: 'fetchConversionFactorsChain' });
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to delete conversion factor: ' + response.statusText,
            type: 'error',
            displayMode: 'transient'
          });
        }
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to delete conversion factor.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return deleteConversionFactorChain;
});
