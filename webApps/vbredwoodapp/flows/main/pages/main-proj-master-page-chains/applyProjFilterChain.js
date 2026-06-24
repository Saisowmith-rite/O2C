/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class applyProjFilterChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var all = $page.variables.allProjects || [];
      var q = ($page.variables.projSearch || '').trim().toLowerCase();
      var model = $page.variables.projModelFilter || 'All';

      var rows = all.filter(function (p) {
        var matchModel = (model === 'All') || (p.revenue_model === model);
        var matchSearch = !q
          || (p.project_name || '').toLowerCase().indexOf(q) !== -1
          || (p.client || '').toLowerCase().indexOf(q) !== -1
          || (p.project_id || '').toLowerCase().indexOf(q) !== -1
          || (p.opportunity || '').toLowerCase().indexOf(q) !== -1;
        return matchModel && matchSearch;
      });

      $page.variables.projectsADP.data = rows;
    }
  }

  return applyProjFilterChain;
});
