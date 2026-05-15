/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class applyFiltersChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var src    = $page.variables.allUnits || [];
      var inUse  = $page.variables.filterInUse;
      var stat   = $page.variables.filterStatus;
      var search = ($page.variables.filterSearch || '').toLowerCase().trim();

      var out = src.filter(function (row) {
        if (inUse === 'Yes' && row.in_use !== true) return false;
        if (inUse === 'No'  && row.in_use === true) return false;
        if (stat && row.status !== stat) return false;
        if (search) {
          var name = (row.unit_name   || '').toLowerCase();
          var desc = (row.description || '').toLowerCase();
          if (name.indexOf(search) === -1 && desc.indexOf(search) === -1) return false;
        }
        return true;
      });

      $page.variables.unitsADP.data = out;
    }
  }

  return applyFiltersChain;
});
