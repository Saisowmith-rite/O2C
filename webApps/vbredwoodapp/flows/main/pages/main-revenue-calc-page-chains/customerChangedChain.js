/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class customerChangedChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var customerId = $page.variables.newCalcCustomerId;

      // Reset project selection
      $page.variables.newCalcProjectId = null;
      $page.variables.resolvedRateCardNumber = '';
      $page.variables.resolvedCurrency = '';

      if (!customerId) {
        $page.variables.projectsADP.data = [];
        return;
      }

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_lov/lovProjectsWithApprovedRatecard',
          queryParams: { customer_id: customerId }
        });

        var projects = (response.ok && response.body.items) ? response.body.items : [];
        $page.variables.projectsADP.data = projects;

        // If only one project, auto-select it
        if (projects.length === 1) {
          $page.variables.newCalcProjectId = projects[0].project_id;
          $page.variables.resolvedRateCardNumber = projects[0].approved_rate_card_number || '';
          $page.variables.resolvedCurrency = projects[0].currency_code || '';
        }
      } catch (err) {
        $page.variables.projectsADP.data = [];
      }
    }
  }

  return customerChangedChain;
});
