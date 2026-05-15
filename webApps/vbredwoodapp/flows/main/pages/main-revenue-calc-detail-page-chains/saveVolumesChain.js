/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveVolumesChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var calcId = $page.variables.calcRecord.calcId;

      if (!calcId) return;

      // Build volumes array from lines
      var volumes = $page.variables.linesArray.map(function(line) {
        return {
          lineId: line.lineId,
          accruedVolume: line.accruedVolume || 0
        };
      });

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_revenuecalc/upsertVolumes',
          uriParams: { id: calcId },
          body: { volumes: volumes }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Volumes saved successfully.',
          type: 'confirmation',
          displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to save volumes.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return saveVolumesChain;
});
