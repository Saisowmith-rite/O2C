/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class toggleUnitStatusChain extends ActionChain {

    async run(context, { unitId, currentStatus } = {}) {
      const { $page } = context;

      if (!unitId) return;

      var newStatus  = (currentStatus === 'Active') ? 'Inactive' : 'Active';
      var actor      = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
      var unitRow    = ($page.variables.allUnits || []).find(function(u) { return u.unit_id === unitId; });
      var unitLabel  = unitRow ? unitRow.unit_name : String(unitId);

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

        try {
          await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerAudit',
            body: {
              entityType:  'Unit',
              entityId:    unitId,
              entityName:  unitLabel,
              action:      'Status Changed',
              oldValue:    currentStatus,
              newValue:    newStatus,
              performedBy: actor
            }
          });
        } catch (e) { console.warn('[audit] Failed to log unit status toggle:', e); }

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
