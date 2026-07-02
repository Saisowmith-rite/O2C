/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class buildClientRoleOptionsChain extends ActionChain {

    /* Filter the "Client Role" dropdown to the rate-card roles that are valid for the
     * resource's selected Country and effective date window:
     *   - labour line country  === selected country
     *   - labour line effective_start_date <= resource Effective Start Date
     *   - labour line effective_end_date   >= resource Effective End Date
     * Roles whose source rows omit country/dates (older backend) are not filtered out,
     * so the dropdown degrades gracefully to the full list. */
    async run(context) {
      const { $page } = context;
      var raw       = $page.variables.rcClientRolesRaw || [];
      var countryId = $page.variables.newRls_country;
      var effStart  = ($page.variables.newRls_effStart || '').slice(0, 10);
      var effEnd    = ($page.variables.newRls_effEnd   || '').slice(0, 10);

      /* Resolve the selected country_id to its country_name so it can be matched
         against the labour line's country (stored as a name, e.g. "India"). */
      var countryName = null;
      var countryOpts = ($page.variables.countryOptions && $page.variables.countryOptions.data) || [];
      countryOpts.forEach(function(o) {
        if (o.value === countryId || String(o.value) === String(countryId)) { countryName = o.label; }
      });

      var seen = {}, opts = [];
      raw.forEach(function(r) {
        /* Country must match when both the selection and the row carry one. */
        if (countryName && r.country &&
            String(r.country).toUpperCase() !== String(countryName).toUpperCase()) { return; }
        /* Role must be effective across the whole resource window. */
        if (effStart && r.effective_start_date && r.effective_start_date > effStart) { return; }
        if (effEnd   && r.effective_end_date   && r.effective_end_date   < effEnd)   { return; }

        var label = r.role_name + (r.grade ? ' (' + r.grade + ')' : '');
        var key   = r.role_id + '|' + label;
        if (!seen[key]) { seen[key] = true; opts.push({ value: r.role_id, label: label }); }
      });
      opts.sort(function(a, b) { return a.label.localeCompare(b.label); });
      $page.variables.clientRoleOptions.data = opts;

      /* Drop the current selection if it is no longer a valid option. */
      var current = $page.variables.newRls_clientRole;
      if (current != null) {
        var stillValid = opts.some(function(o) { return o.value === current || String(o.value) === String(current); });
        if (!stillValid) { $page.variables.newRls_clientRole = null; }
      }

      /* Corp Rate: look up as soon as staffed role + country are both known.
         Corp cost = f(staffed role, country) — independent of client role selection.
         This fires after auto-cascade (role→grade→country) and on manual country change,
         so PM and Scrum Master both get their correct rate without waiting for client role. */
      var staffedName  = $page.variables.newRls_roleName;
      var staffedGrade = $page.variables.newRls_grade;
      if (staffedName && countryId) {
        var corpRows = $page.variables.corpRateMasterRaw || [];
        var corpMatch = null;
        for (var ci = 0; ci < corpRows.length; ci++) {
          var cr = corpRows[ci];
          if (cr.role_name === staffedName && cr.country_id == countryId) {
            if (!staffedGrade || cr.grade === staffedGrade) { corpMatch = cr; break; }
            if (!corpMatch) corpMatch = cr;
          }
        }
        if (corpMatch && corpMatch.cost_per_hr != null) {
          $page.variables.newRls_corpRate = String(corpMatch.cost_per_hr);
        }
      }
    }
  }

  return buildClientRoleOptionsChain;
});
