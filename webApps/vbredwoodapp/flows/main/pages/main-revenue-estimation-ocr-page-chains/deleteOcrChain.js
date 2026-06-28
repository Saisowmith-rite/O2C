/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_uat';

  class deleteOcrChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var ocrId        = $page.variables.pendingDeleteOcrId;
      var estimationId = $page.variables.estimationId;
      if (!ocrId) return;

      try {
        /*
         * DELETE :id/other-costs/:cost_id
         * VBCS catalog: deleteOcrLine → DELETE {base}/:id/other-costs/:cost_id
         *   uri params: id = estimationId, cost_id = ocrId
         */
        var response = await Actions.callRest(context, {
          endpoint:  'oc_estimation/deleteOtherCost',
          uriParams: { id: estimationId, cost_id: ocrId }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Deleted',
          message: 'Line removed.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        /* Recompute P&L so the KPI cards reflect the change */
        try {
          await fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/save', {
            method: 'POST', credentials: 'include',
            headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
            body: JSON.stringify({ actor: 'VBCS' })
          });
        } catch(e) { /* non-fatal */ }

        await Actions.callChain(context, { chain: 'loadOcrChain' });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to delete line.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return deleteOcrChain;
});
