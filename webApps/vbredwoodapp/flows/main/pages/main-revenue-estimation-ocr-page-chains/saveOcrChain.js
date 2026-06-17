/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveOcrChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      var editOcrId    = $page.variables.editOcrId;
      var isEdit       = !!editOcrId;

      /* Build monthly_amounts map: { "JUN 26": 1000, "JUL 26": 500, ... } */
      var flatMonths  = $page.variables.newOcr_flatMonths || [];
      var amountsMap  = $page.variables.newOcr_amounts    || {};
      var monthly     = {};
      var totalAmount = 0;
      flatMonths.forEach(function(m) {
        var val = Number(amountsMap[String(m.slot)]) || 0;
        monthly[m.label] = val;
        totalAmount += val;
      });

      var body = {
        estimation_id:    estimationId,
        category:         $page.variables.newOcr_category,
        cost_type:        $page.variables.newOcr_costType,
        vendor_name:      $page.variables.newOcr_vendorName   || null,
        description:      $page.variables.newOcr_description  || null,
        monthly_amounts:  monthly,
        total_amount:     totalAmount
      };

      try {
        var endpoint  = isEdit ? 'oc_estimation/updateOcrLine' : 'oc_estimation/addOcrLine';
        var uriParams = isEdit ? { id: editOcrId } : {};

        var response = await Actions.callRest(context, { endpoint, uriParams, body });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Saved',
          message: isEdit ? 'Line updated.' : 'Line added.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        $page.variables.editOcrId = null;
        await Actions.callChain(context, { chain: 'loadOcrChain' });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to save line.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return saveOcrChain;
});
