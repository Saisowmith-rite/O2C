/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Build newRls_hcView — the flat, editable list of months for the selected year
     filter. It's a PAGE VARIABLE (observable), so the grid's two-way-bound inputs
     hold their value. Edits are synced back to newRls_headcountYears (source of
     truth for Save + totals) by monthId in the cell's on-value-changed handler. */
  class buildHcViewChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var years  = $page.variables.newRls_headcountYears || [];
      var filter = $page.variables.newRls_hcYearFilter;

      var months;
      if (!filter || filter === 'all') {
        months = years.reduce(function (acc, b) { return acc.concat(b.months || []); }, []);
      } else {
        var band = years.filter(function (b) { return b.groupId === filter; })[0];
        months = band ? (band.months || []) : [];
      }

      $page.variables.newRls_hcView = months.map(function (m) {
        return {
          monthId:     m.monthId,
          label:       m.label,
          value:       m.value,
          periodYear:  m.periodYear,
          periodMonth: m.periodMonth,
          monthIndex:  m.monthIndex,
          isOverride:  m.isOverride || 'N'
        };
      });
    }
  }

  return buildHcViewChain;
});
