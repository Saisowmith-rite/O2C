/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class onEstimationSelectedChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var selected = $page.variables.estimationsFirstSelectedRow;
      if (!selected) return;
      // JET first-selected-row: { key, data, metadata }
      // key === keyAttributes value (estimation_id); data is the full row object
      var id = selected.key != null ? selected.key
             : (selected.data && selected.data.estimation_id);
      if (!id) return;

      $page.variables.pendingViewEstimationId = null;
      $page.variables.pendingViewEstimationId = id;
    }
  }

  return onEstimationSelectedChain;
});
