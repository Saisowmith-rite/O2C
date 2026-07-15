/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Back from Version History -> the Accrual Detail it was opened from.
   */
  class accrualNavChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      $application.variables.activeNav = 'main-accrual-list';
      await Actions.navigateToPage(context, {
        page: 'main-accrual-detail',
        params: { accrualId: $page.variables.accrualId }
      });
    }
  }

  return accrualNavChain;
});
