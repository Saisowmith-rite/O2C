/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class buildCorpRoleSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var roles = $page.variables.allCorpRoles || [];

      var nameSet = {}, gradeSet = {}, complexitySet = {};
      roles.forEach(function(r) {
        if (r.role_name)       nameSet[r.role_name]             = true;
        if (r.grade)           gradeSet[r.grade]                = true;
        if (r.skill_complexity) complexitySet[r.skill_complexity] = true;
      });

      $page.variables.roleNameOptionsADP.data  = Object.keys(nameSet).sort().map(function(n) { return { value: n, label: n }; });
      $page.variables.gradeOptionsADP.data     = Object.keys(gradeSet).sort().map(function(n) { return { value: n, label: n }; });
      $page.variables.complexityOptionsADP.data = Object.keys(complexitySet).sort().map(function(n) { return { value: n, label: n }; });
    }
  }

  return buildCorpRoleSmartFilterOptionsChain;
});
