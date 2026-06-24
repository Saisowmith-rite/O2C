/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class applyAccrualFilterChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var all = $page.variables.allAccruals || [];
      var q = ($page.variables.accrualSearch || '').trim().toLowerCase();
      var status = $page.variables.accrualStatusFilter || 'All';

      var rows = all.filter(function (a) {
        var matchStatus = (status === 'All') || (a.status === status);
        var matchSearch = !q
          || (a.project_name || '').toLowerCase().indexOf(q) !== -1
          || (a.client || '').toLowerCase().indexOf(q) !== -1
          || (a.opportunity || '').toLowerCase().indexOf(q) !== -1
          || (a.project_id || '').toLowerCase().indexOf(q) !== -1;
        return matchStatus && matchSearch;
      });

      $page.variables.accrualsADP.data = rows;
    }
  }

  return applyAccrualFilterChain;
});
