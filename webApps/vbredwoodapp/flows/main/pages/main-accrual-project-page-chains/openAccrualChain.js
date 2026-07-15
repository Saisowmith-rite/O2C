/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Opens the Accrual Detail page for the selected accrual (by accrual_id).
   */
  class openAccrualChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var id = $page.variables.ap_pendingAccrualId;
      if (id == null) return;
      $application.variables.activeNav = 'main-accrual-list';
      await Actions.navigateToPage(context, {
        page: 'main-accrual-detail',
        params: { accrualId: id }
      });
    }
  }

  return openAccrualChain;
});
