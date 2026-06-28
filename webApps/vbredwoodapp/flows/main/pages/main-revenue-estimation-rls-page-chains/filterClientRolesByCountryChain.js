/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class filterClientRolesByCountryChain extends ActionChain {

    /* Fires when newRls_country, newRls_effStart, or newRls_effEnd changes.
     *
     * Filters clientRoleOptions from rcRolesRaw (loaded at page entry) to only
     * show RC labour lines that match:
     *   1. The selected country (country_id)
     *   2. The effective date range — RC line must overlap with resource dates
     *      (RC end >= resource start AND RC start <= resource end)
     *
     * When no country is selected: shows all RC roles (no filter).
     * When RC has no labour lines (rcRolesRaw empty): fallback remains
     * as-is (corp master roles set by loadRlsChain are not modified here).
     *
     * Also resets newRls_clientRole and newRls_billRate when the country
     * changes so a stale role selection for the old country is cleared.
     */
    async run(context) {
      const { $page } = context;

      var allRoles  = $page.variables.rcRolesRaw || [];
      if (allRoles.length === 0) return; // corp master fallback already set

      var countryId = $page.variables.newRls_country;
      var effStart  = $page.variables.newRls_effStart || '';
      var effEnd    = $page.variables.newRls_effEnd   || '';

      var filtered = allRoles.filter(function(r) {
        /* Country filter — skip if no country selected */
        if (countryId != null && countryId !== '') {
          if (r.country_id == null || String(r.country_id) !== String(countryId)) {
            return false;
          }
        }

        /* Date overlap filter — skip if dates not yet entered */
        if (effStart && r.effective_end_date) {
          if (r.effective_end_date < effStart) return false;
        }
        if (effEnd && r.effective_start_date) {
          if (r.effective_start_date > effEnd) return false;
        }

        return true;
      });

      var opts = filtered.map(function(r) {
        return { value: r.role_id, label: r.role_name + (r.grade ? ' (' + r.grade + ')' : '') };
      });
      opts.sort(function(a, b) { return a.label.localeCompare(b.label); });
      $page.variables.clientRoleOptions.data = opts;

      /* Clear stale client role selection if it is no longer in the filtered list */
      var current = $page.variables.newRls_clientRole;
      if (current != null) {
        var stillValid = filtered.some(function(r) { return r.role_id == current; });
        if (!stillValid) {
          $page.variables.newRls_clientRole = null;
          $page.variables.newRls_billRate   = '';
        }
      }
    }
  }

  return filterClientRolesByCountryChain;
});
