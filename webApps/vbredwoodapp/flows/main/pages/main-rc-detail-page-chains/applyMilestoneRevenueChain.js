/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Reconcile action for Capacity / Milestone rate cards. When a milestone would
   * push the running total past the header's Estimated Revenue, saveLineToLocalChain
   * blocks it and stashes the new total in milestoneSuggestedRevenue. This chain
   * (fired by the "Set Estimated Revenue to N" button in the line dialog) bumps the
   * header's Estimated Revenue to that total and re-runs the save so the milestone
   * goes through — and the numbers then sum exactly for submit.
   */
  class applyMilestoneRevenueChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var suggested = Number($page.variables.milestoneSuggestedRevenue || 0);
      if (!(suggested > 0)) return;

      // Reassign the whole header object so the two-way binding on the Estimated
      // Revenue field refreshes (nested writes don't reliably notify the UI here).
      $page.variables.headerRecord = Object.assign({}, $page.variables.headerRecord, {
        estimatedRevenue: suggested
      });
      $page.variables.isDirty = true;

      $page.variables.lineDialogError           = '';
      $page.variables.milestoneSuggestedRevenue = 0;

      await Actions.callChain(context, { chain: 'saveLineToLocalChain' });
    }
  }

  return applyMilestoneRevenueChain;
});
