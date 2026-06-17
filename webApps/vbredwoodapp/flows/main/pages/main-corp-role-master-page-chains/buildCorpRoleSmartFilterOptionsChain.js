/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class buildCorpRoleSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var roles = $page.variables.allCorpRoles || [];

      var nameSet = {}, gradeSet = {}, complexitySet = {}, roleCodeSet = {}, skillsSet = {};
      roles.forEach(function(r) {
        if (r.role_name)        nameSet[r.role_name]              = true;
        if (r.grade)            gradeSet[r.grade]                 = true;
        if (r.skill_complexity) complexitySet[r.skill_complexity] = true;
        if (r.role_code)        roleCodeSet[r.role_code]          = true;
        if (r.skills)           skillsSet[r.skills]               = true;
      });

      function toOpts(set) { return Object.keys(set).sort().map(function(n) { return { value: n, label: n }; }); }

      $page.variables.roleNameOptionsADP.data   = toOpts(nameSet);
      $page.variables.gradeOptionsADP.data      = toOpts(gradeSet);
      $page.variables.complexityOptionsADP.data = toOpts(complexitySet);
      $page.variables.roleCodeOptionsADP.data   = toOpts(roleCodeSet);
      $page.variables.skillsOptionsADP.data     = toOpts(skillsSet);
    }
  }

  return buildCorpRoleSmartFilterOptionsChain;
});
