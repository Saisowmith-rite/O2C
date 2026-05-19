/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class toggleUnitStatusChain extends ActionChain {

    async run(context, { unitId, currentStatus } = {}) {
      const { $page } = context;

      if (!unitId) return;

      var newStatus = (currentStatus === 'Active') ? 'Inactive' : 'Active';

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_masters/patchCatalogueUnit',
          uriParams: { unit_id: unitId },
          body: { status: newStatus }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Unit status changed to ' + newStatus + '.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        var units = $page.variables.allUnits || [];
        var idx = units.findIndex(function(u) { return u.unit_id === unitId; });
        if (idx !== -1) { units[idx].status = newStatus; }
        var updated = units.slice();
        $page.variables.allUnits = updated;
        $page.variables.unitsADP.data = updated;
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to toggle unit status.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return toggleUnitStatusChain;
});
