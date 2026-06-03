/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteConversionFactorChain extends ActionChain {

    async run(context, { conversionId } = {}) {
      const { $page } = context;

      if (!conversionId) return;

      var actor  = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
      var cfRow  = ($page.variables.allConversionFactors || []).find(function(c) { return c.conversion_id === conversionId; });
      var cfLabel = cfRow ? cfRow.currency_from + ' → ' + cfRow.currency_to : String(conversionId);

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/deleteConversionFactor',
          uriParams: { conversion_id: conversionId }
        });

        if (response.ok || response.status === 204) {
          try {
            await Actions.callRest(context, {
              endpoint: 'oc_masters/createCustomerAudit',
              body: {
                entityType:  'Conversion Factor',
                entityId:    conversionId,
                entityName:  cfLabel,
                action:      'Deleted',
                oldValue:    cfRow ? 'From: ' + cfRow.currency_from + ' | To: ' + cfRow.currency_to + ' | Rate: ' + cfRow.multiplier_rate : null,
                newValue:    null,
                performedBy: actor
              }
            });
          } catch (e) { console.warn('[audit] Failed to log conversion factor delete:', e); }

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
