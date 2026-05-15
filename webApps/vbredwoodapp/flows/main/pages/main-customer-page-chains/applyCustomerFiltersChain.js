/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class applyCustomerFiltersChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var src   = $page.variables.allCustomers || [];
      var grp   = $page.variables.filterCustomersGroup;
      var stat  = $page.variables.filterCustomersStatus;

      var out = src.filter(function (row) {
        if (grp  && row.group_name !== grp)  return false;
        if (stat && row.status     !== stat) return false;
        return true;
      });

      $page.variables.customersADP.data = out;
    }
  }

  return applyCustomerFiltersChain;
});
