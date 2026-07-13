/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';

  class saveOcrChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var estimationId = $page.variables.estimationId;
      /* savingOcrId is stashed by the Save Line button at click time — editOcrId
         alone is unreliable here because closing the dialog can reset it before
         this chain runs, turning an edit into a duplicate insert. */
      var editOcrId    = $page.variables.savingOcrId != null
                           ? $page.variables.savingOcrId
                           : $page.variables.editOcrId;

      /* Build months array: [{label: "JUN 26", amount: 1000}, ...] */
      var flatMonths = $page.variables.newOcr_flatMonths || [];
      var amountsMap = $page.variables.newOcr_amounts    || {};
      var months = flatMonths.map(function(m) {
        return {
          label:  m.label,
          amount: Number(amountsMap[String(m.slot)]) || 0
        };
      });

      /*
       * Single upsert endpoint handles both add (ocrId=null → INSERT)
       * and edit (ocrId set → UPDATE).  Maps to:
       *   POST :id/other-costs/upsert  (uriParam id = estimationId)
       *
       * VBCS service catalog:
       *   addOcrLine   → POST  {base}/:id/other-costs/upsert  (uri param: id)
       *   updateOcrLine → POST  {base}/:id/other-costs/upsert  (uri param: id)
       */
      var body = {
        ocrId:       editOcrId || null,
        category:    $page.variables.newOcr_category,
        costType:    $page.variables.newOcr_costType,
        vendorName:  $page.variables.newOcr_vendorName  || null,
        description: $page.variables.newOcr_description || null,
        months:      months,
        user:        ($application.variables.currentEmail || $application.variables.userName || '')
      };

      try {
        /* Use addOcrLine for both add and edit — ORDS handler uses
           ocrId to decide INSERT vs UPDATE */
        var response = await Actions.callRest(context, {
          endpoint:  'oc_estimation/upsertOtherCosts',
          uriParams: { id: estimationId },
          body:      body
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Saved',
          message: editOcrId ? 'Line updated.' : 'Line added.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        $page.variables.addLineDialogOpen = false;
        $page.variables.editOcrId   = null;
        $page.variables.savingOcrId = null;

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
          message: err.message || 'Failed to save line.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return saveOcrChain;
});
