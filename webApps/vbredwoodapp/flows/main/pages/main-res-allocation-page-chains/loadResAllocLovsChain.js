/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadResAllocLovsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      function toOpts(set) {
        return Object.keys(set).sort().map(function (n) { return { value: n, label: n }; });
      }

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_corp_master/listCorpRates'
        });

        if (response.ok) {
          var rates = response.body.items || [];
          $page.variables.corpRatesData = rates;

          var roleSet = {}, gradeSet = {};
          rates.forEach(function (r) {
            if (r.role_name) roleSet[r.role_name] = true;
            if (r.grade)     gradeSet[r.grade] = true;
          });

          if (Object.keys(roleSet).length) {
            $page.variables.roleNameOptionsADP.data = toOpts(roleSet);
            $page.variables.gradeOptionsADP.data = toOpts(gradeSet);
            return;
          }
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        // Fall through to seed fallback below
      }

      // Fallback (keeps the Role Name / Grade dropdowns usable if the rate service is unavailable)
      var roles = ['Business Analyst', 'DevOps Engineer', 'Java Developer', 'Project Manager', 'QA Engineer', 'UX Designer'];
      var grades = ['G2', 'G3', 'G4', 'G5'];
      $page.variables.roleNameOptionsADP.data = roles.map(function (n) { return { value: n, label: n }; });
      $page.variables.gradeOptionsADP.data = grades.map(function (n) { return { value: n, label: n }; });
    }
  }

  return loadResAllocLovsChain;
});
