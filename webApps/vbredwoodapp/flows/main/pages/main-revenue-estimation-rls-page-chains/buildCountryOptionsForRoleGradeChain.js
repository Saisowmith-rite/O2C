/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class buildCountryOptionsForRoleGradeChain extends ActionChain {

    /* Cascade: when Role Name / Grade changes, narrow the Country dropdown to
     * only the countries that have a Corporate Rate for that role + grade. */
    async run(context) {
      const { $page } = context;
      var roleName = $page.variables.newRls_roleName;
      var grade = $page.variables.newRls_grade;
      var rows = $page.variables.corpRateMasterRaw || [];

      var seen = {}, opts = [];
      rows.forEach(function (r) {
        if (r.role_name === roleName && r.grade === grade) {
          var cid = (r.country_id != null) ? r.country_id : r.country_name;
          if (cid != null && cid !== '' && !seen[cid]) {
            seen[cid] = true;
            opts.push({ value: cid, label: r.country_name || String(cid) });
          }
        }
      });
      opts.sort(function (a, b) { return String(a.label).localeCompare(String(b.label)); });
      $page.variables.countryOptions.data = opts;

      // Keep the selected country valid for the chosen role + grade
      var current = $page.variables.newRls_country;
      var stillValid = opts.some(function (o) { return o.value === current; });
      if (!stillValid) {
        $page.variables.newRls_country = (opts.length === 1) ? opts[0].value : null;
      }
    }
  }

  return buildCountryOptionsForRoleGradeChain;
});
