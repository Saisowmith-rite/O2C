/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadAdjustChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      $page.variables.isFetching = true;
      try {
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_estimation/getAdjustRevenue',
          uriParams: { id: estimationId }
        });
        if (resp && (resp.ok || resp.status === 304)) {
          var body = resp.body || {};
          if (typeof body === 'string') { try { body = JSON.parse(body); } catch (e) { body = {}; } }
          // Always start the Adjust Revenue form clean: empty editable input and
          // no status banners. The saved target is not pre-filled, so the form
          // stays cleared after a Save (Adjusted Revenue / Margin % / Discount %
          // show their placeholder / "—", and neither the green "applied
          // uniformly" nor the amber "target saved" line lingers on reload).
          $page.variables.adjustedRevenue = null;
          $page.variables.discountApplied = false;
          $page.variables.adjustmentSaved = false;
        }
      } catch (e) {
        /* No saved adjustment yet — non-fatal */
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadAdjustChain;
});
