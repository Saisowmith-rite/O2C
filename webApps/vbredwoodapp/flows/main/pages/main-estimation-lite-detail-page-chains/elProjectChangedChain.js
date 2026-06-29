/* Copyright (c) 2026, Oracle and/or its affiliates */
define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  function pad2(n) { return (n < 10 ? '0' : '') + n; }

  /* Project → set Project ID, then pull that project's accruals so each month's
     Accrual Status reads live from Accrual Confirmation. */
  class elProjectChangedChain extends ActionChain {
    async run(context) {
      const { $page } = context;
      var projName = $page.variables.el_project;

      if (!projName) {
        $page.variables.el_projId = '';
        $page.variables.el_projPk = null;
        $page.variables.elAccrualStatusMap = {};
        await Actions.callChain(context, { chain: 'elBuildMonthsChain' });
        return;
      }

      var p = ($page.variables.elAllProjects || []).find(function (x) { return x.project_name === projName; });
      $page.variables.el_projId = p ? (p.project_number || '') : '';
      $page.variables.el_projPk = p ? p.project_id : null;

      // Live accrual status per month for this project.
      var statusMap = {};
      if (p && p.project_id != null) {
        try {
          var resp = await Actions.callRest(context, {
            endpoint: 'oc_accrual/getAccrualsByProject',
            uriParams: { projectId: p.project_id },
            queryParams: { nocache: Date.now() }
          });
          if (resp.ok) {
            ((resp.body && resp.body.items) || []).forEach(function (a) {
              if (a.period_year && a.period_month) {
                statusMap[a.period_year + '-' + pad2(a.period_month)] = a.status || 'Draft';
              }
            });
          }
        } catch (e) { /* leave empty → Not Confirmed */ }
      }
      $page.variables.elAccrualStatusMap = statusMap;

      await Actions.callChain(context, { chain: 'elBuildMonthsChain' });
    }
  }
  return elProjectChangedChain;
});
