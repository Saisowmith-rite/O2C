/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  const SYM = { USD: '$', INR: '₹', GBP: '£', EUR: '€' };

  /**
   * Capacity total depends on the chosen Revenue Source (BRD §4.5):
   *   - "time"      → Σ (Billable Hrs × Rate) across resources
   *   - "milestone" → Σ milestone amounts DUE THIS MONTH (computed against the
   *                   milestones from the revenue model definition)
   * The PM selects the source before confirming the accrual.
   */
  class capRecalcChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var sym = SYM[$page.variables.ad_currency] || '$';
      var total;

      if ($page.variables.capRevSource === 'milestone') {
        var ms = $page.variables.msMilestones || [];
        total = ms.reduce(function (sum, m) {
          // Only milestones due in the current accrual month contribute.
          return sum + (m.confirm_state === 'current' ? (Number(m.amount_num) || 0) : 0);
        }, 0);
      } else {
        var rows = $page.variables.capRows || [];
        total = rows.reduce(function (sum, r) {
          return sum + ((Number(r.billable) || 0) * (Number(r.rate) || 0));
        }, 0);
      }

      $page.variables.capTotalDisplay = sym + total.toLocaleString('en-US');
    }
  }

  return capRecalcChain;
});
