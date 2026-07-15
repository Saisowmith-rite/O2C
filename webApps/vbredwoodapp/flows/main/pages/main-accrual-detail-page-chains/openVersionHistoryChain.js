/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Opens the Version History page for this accrual (separate page, like rate
   * cards). The page loads the version snapshots itself from the accrual id.
   */
  class openVersionHistoryChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var id = $page.variables.ad_accrualId;
      if (id == null) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Unavailable', message: 'No accrual is loaded.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }
      $application.variables.activeNav = 'main-accrual-list';
      await Actions.navigateToPage(context, {
        page: 'main-accrual-version-history',
        params: { accrualId: id }
      });
    }
  }

  return openVersionHistoryChain;
});
