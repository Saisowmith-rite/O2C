/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class applyGroupFiltersChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var src  = $page.variables.allCustomerGroups || [];
      var stat = $page.variables.filterGroupsStatus;

      var out = src.filter(function (row) {
        if (stat && row.status !== stat) return false;
        return true;
      });

      $page.variables.customerGroupsADP.data = out;
    }
  }

  return applyGroupFiltersChain;
});
