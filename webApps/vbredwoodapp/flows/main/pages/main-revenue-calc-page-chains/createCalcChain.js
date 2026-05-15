/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class createCalcChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var projectId  = $page.variables.newCalcProjectId;
      var periodFrom = $page.variables.newCalcPeriodFrom;
      var periodTo   = $page.variables.newCalcPeriodTo;

      if (!projectId || !periodFrom || !periodTo) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Please select a project and both Period From and Period To.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      // Validate end > start
      if (new Date(periodTo) <= new Date(periodFrom)) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Period To must be after Period From.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_revenuecalc/createRevenueCalc',
          body: {
            projectId: projectId,
            periodFrom: periodFrom,
            periodTo: periodTo,
            createdBy: 'VBCS_USER'
          }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var result = response.body;

        document.getElementById('newCalcDialog').close();

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Calculation ' + (result.calcNumber || '') + ' created.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        // Navigate to detail page
        await Actions.navigateToPage(context, {
          page: 'main-revenue-calc-detail',
          params: { calcId: result.calcId }
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to create calculation.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return createCalcChain;
});
