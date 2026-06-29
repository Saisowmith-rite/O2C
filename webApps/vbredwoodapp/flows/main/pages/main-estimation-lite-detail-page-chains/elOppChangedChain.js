/* Copyright (c) 2026, Oracle and/or its affiliates */
define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Opportunity → set Opportunity ID and list its Project(s). If exactly one
     project is linked, auto-select it; otherwise let the user choose. */
  class elOppChangedChain extends ActionChain {
    async run(context) {
      const { $page } = context;
      var oppName = $page.variables.el_opp;
      var client  = $page.variables.el_client;

      if (!oppName) {
        $page.variables.el_oppId = '';
        $page.variables.elProjectOptionsADP.data = [];
        if ($page.variables.el_project) $page.variables.el_project = '';
        return;
      }

      var opp = ($page.variables.elAllOpps || []).find(function (o) {
        return o.opportunity_name === oppName && (o.client_name || '') === client;
      }) || ($page.variables.elAllOpps || []).find(function (o) { return o.opportunity_name === oppName; });

      $page.variables.el_oppId = opp ? (opp.opportunity_code || String(opp.opportunity_id || '')) : '';

      var oppId = opp ? opp.opportunity_id : null;
      var projs = ($page.variables.elAllProjects || []).filter(function (p) {
        return p.opportunity_id === oppId;
      });
      $page.variables.elProjectOptionsADP.data = projs.map(function (p) {
        return { value: p.project_name, label: p.project_name };
      });

      if (projs.length === 1) {
        // Auto-select the single linked project (fires elProjectChangedChain).
        $page.variables.el_project = projs[0].project_name;
      } else if ($page.variables.el_project &&
                 !projs.some(function (p) { return p.project_name === $page.variables.el_project; })) {
        $page.variables.el_project = '';   // user must pick among multiple
      }
    }
  }
  return elOppChangedChain;
});
