/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class toggleHoldChain extends ActionChain {

    async run(context, { value } = {}) {
      const { $page } = context;
      var calcId = $page.variables.calcRecord.calcId;

      if (!calcId || !value) return;

      // value format: "lineId|Y" or "lineId|N"
      var parts = String(value).split('|');
      var lineId = parseInt(parts[0], 10);
      var holdFlag = parts[1];

      if (isNaN(lineId)) return;

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_revenuecalc/holdCalcLine',
          uriParams: { id: calcId, line_id: lineId },
          body: { actor: 'VBCS_USER', holdFlag: holdFlag }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: holdFlag === 'Y' ? 'Line placed on hold.' : 'Hold released.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        // Update local line state
        for (var i = 0; i < $page.variables.linesArray.length; i++) {
          if ($page.variables.linesArray[i].lineId === lineId) {
            $page.variables.linesArray[i].holdFlag = holdFlag;
            break;
          }
        }
        // Rebuild ADP
        $page.variables.linesADP.data = $page.variables.linesArray.slice();

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to toggle hold.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return toggleHoldChain;
});
