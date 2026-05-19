/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class toggleConversionFactorStatusChain extends ActionChain {

    async run(context, { conversionId, currentStatus } = {}) {
      const { $page } = context;

      if (!conversionId) return;

      var newStatus = (currentStatus === 'Active') ? 'Inactive' : 'Active';

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_masters/patchConversionFactor',
          uriParams: { conversion_id: conversionId },
          body: { status: newStatus }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Conversion factor status changed to ' + newStatus + '.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        var cfs = $page.variables.allConversionFactors || [];
        var idx = cfs.findIndex(function(c) { return c.conversion_id === conversionId; });
        if (idx !== -1) { cfs[idx].status = newStatus; }
        var updated = cfs.slice();
        $page.variables.allConversionFactors = updated;
        $page.variables.conversionFactorsADP.data = updated;
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to toggle conversion factor status.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return toggleConversionFactorStatusChain;
});
