/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openEditUnitChain extends ActionChain {

    async run(context, { unitId } = {}) {
      const { $page } = context;

      if (!unitId) return;

      var units = $page.variables.allUnits || [];
      var row = units.find(function(u) { return u.unit_id === unitId; });
      if (!row) return;

      $page.variables.editingUnitId = unitId;
      $page.variables.newUnitRecord = {
        unit_name:      row.unit_name || '',
        description:    row.description || '',
        effective_date: row.effective_date || null
      };
      document.getElementById('addUnitDialog').open();
    }
  }

  return openEditUnitChain;
});
