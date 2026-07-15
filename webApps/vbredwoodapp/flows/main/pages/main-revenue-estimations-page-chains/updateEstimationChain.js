/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class updateEstimationChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      var id            = $page.variables.editEst_id;
      var opportunity   = $page.variables.editEst_opportunity;
      var opportunityId = $page.variables.editEst_opportunityId;
      var currency      = $page.variables.editEst_currency;
      var contractNumber = $page.variables.editEst_contractNumber;
      var startDate     = $page.variables.editEst_startDate;
      var endDate       = $page.variables.editEst_endDate;
      var transitionEnd = $page.variables.editEst_transitionEndDate;

      if (!id || (!opportunityId && !opportunity) || !currency || !startDate || !endDate) return;

      try {
        /* The ORDS handler reads camelCase keys and only updates fields that are
         * non-null (NVL-coalesced against the existing value). Client and Project #
         * are intentionally not updatable; revenue model is fixed once created. */
        var response = await Actions.callRest(context, {
          endpoint:  'oc_estimation/updateEstimation',
          uriParams: { id: id },
          body: {
            opportunityId:     opportunityId ? Number(opportunityId) : null,
            opportunityName:   opportunity || null,
            currencyCode:      currency || null,
            contractNumber:    contractNumber || null,
            startDate:         startDate || null,
            endDate:           endDate   || null,
            transitionEndDate: transitionEnd || null,
            updatedBy:         $application.variables.currentEmail || $application.variables.userName || ''
          }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Saved',
          message: 'Estimation ' + ($page.variables.editEst_estimationNumber || '') + ' updated.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'loadEstimationsChain' });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to update estimation.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return updateEstimationChain;
});
