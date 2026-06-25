/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Loads units that may be tagged to an item: active units NOT already
   * tagged to another item. When editing, pass itemId so the item's own
   * current unit stays selectable.
   */
  class fetchAssignableUnitsChain extends ActionChain {

    async run(context, { itemId } = {}) {
      const { $page } = context;

      try {
        var opts = { endpoint: 'oc_lov/lovAssignableUnits' };
        if (itemId) { opts.uriParams = { item_id: itemId }; }

        var response = await Actions.callRest(context, opts);

        if (response.ok) {
          var units = (response.body.items || []).map(function(u) {
            return { unit_id: u.unit_id, unit_name: u.unit_name, description: u.description };
          });
          $page.variables.unitsLovADP.data = units;
        } else {
          $page.variables.unitsLovADP.data = [];
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        $page.variables.unitsLovADP.data = [];
      }
    }
  }

  return fetchAssignableUnitsChain;
});
