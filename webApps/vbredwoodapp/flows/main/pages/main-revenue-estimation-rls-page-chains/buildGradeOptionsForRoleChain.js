/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class buildGradeOptionsForRoleChain extends ActionChain {

    /* Cascade: when Role Name changes, narrow the Grade dropdown to only the
     * grade(s) that the selected role has in the Corporate Rate Master. */
    async run(context) {
      const { $page } = context;
      var roleName = $page.variables.newRls_roleName;
      var rows = $page.variables.corpRateMasterRaw || [];

      var gradeSet = {};
      rows.forEach(function (r) {
        if (r.role_name === roleName && r.grade) gradeSet[r.grade] = true;
      });
      var grades = Object.keys(gradeSet).sort();

      $page.variables.gradeOptions.data = grades.map(function (g) {
        return { value: g, label: g };
      });

      // Corp rate depends on staffed role — clear so onClientRoleSelectedChain re-fetches it
      $page.variables.newRls_corpRate = null;

      // Keep the selected grade valid for the chosen role (each role maps to one grade)
      var current = $page.variables.newRls_grade;
      if (grades.length === 1) {
        $page.variables.newRls_grade = grades[0];
      } else if (grades.indexOf(current) === -1) {
        $page.variables.newRls_grade = grades.length ? grades[0] : '';
      }
    }
  }

  return buildGradeOptionsForRoleChain;
});
