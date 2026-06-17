/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveGeneralInputsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      $page.variables.isSaving = true;

      try {
        var vals      = $page.variables.gi_values || {};
        var giCountry = $page.variables.gi_country || '';
        var countries = giCountry ? [giCountry] : [];

        /* Trim arrays to the active year count to avoid sending unused zeros */
        var activeCount = ($page.variables.gi_hasYear0 ? 1 : 0) + ($page.variables.gi_yearCount || 1);

        function trim(arr) {
          return (Array.isArray(arr) ? arr : [0, 0, 0, 0, 0, 0]).slice(0, activeCount);
        }

        var body = {
          estimation_id:        estimationId,
          travel:               trim(vals.travel),
          contingency:          trim(vals.contingency),
          commissions:          trim(vals.commissions),
          innovFund:            trim(vals.innovFund),
          mgmtOverheads:        trim(vals.mgmtOverheads),
          sgaCosts:             trim(vals.sgaCosts),
          annualRateDiscount:   trim(vals.annualRateDiscount),
          contractorCOLA:       trim(vals.contractorCOLA),
          applicableCountries:  countries
        };

        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/saveGeneralInputs',
          uriParams: { id: estimationId },
          body: body
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Saved',
          message: 'General inputs saved successfully.',
          type: 'confirmation',
          displayMode: 'transient'
        });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to save general inputs.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isSaving = false;
      }
    }
  }

  return saveGeneralInputsChain;
});
