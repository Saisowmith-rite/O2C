/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openNewCalcDialogChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      // Reset dialog fields
      $page.variables.newCalcCustomerId = null;
      $page.variables.newCalcProjectId = null;
      $page.variables.newCalcPeriodFrom = null;
      $page.variables.newCalcPeriodTo = null;
      $page.variables.resolvedRateCardNumber = '';
      $page.variables.resolvedCurrency = '';
      $page.variables.projectsADP.data = [];

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_lov/lovActiveCustomers'
        });
        if (response.ok) {
          $page.variables.customersADP.data = response.body.items || [];
        }
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Warning',
          message: 'Failed to load customers: ' + (err.message || ''),
          type: 'warning',
          displayMode: 'transient'
        });
      }

      document.getElementById('newCalcDialog').open();
    }
  }

  return openNewCalcDialogChain;
});
