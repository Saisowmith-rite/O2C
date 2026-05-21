/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchUnitsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getCatalogueUnits'
        });

        if (response.ok) {
          var units = response.body.items || [];
          var inUseIds = $page.variables.inUseUnitIds || [];

          // Enrich with in_use flag
          units.forEach(function(unit) {
            unit.in_use = inUseIds.indexOf(unit.unit_id) !== -1;
          });

          // Sort by created_on ascending
          units.sort(function(a, b) {
            return (a.created_on || '').localeCompare(b.created_on || '');
          });

          $page.variables.allUnits = units;
          $page.variables.unitsADP.data = units;
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to fetch units: ' + response.statusText,
            type: 'error',
            displayMode: 'transient'
          });
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load units.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.functions.fixOverviewPageSpacing();
        $page.functions.fixSmartSearchPlaceholder('Search Units...');
      }
    }
  }

  return fetchUnitsChain;
});
