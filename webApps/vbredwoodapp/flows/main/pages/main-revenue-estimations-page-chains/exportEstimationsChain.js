/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  // Orchestration only — all export logic lives in the page module
  // (getEstimationsExportData / exportToCSV in the JavaScript tab).
  class exportEstimationsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      // Busy flag — the export now pulls per-estimation detail, so it can take a
      // moment; the button reflects this via disabled + "Exporting…" label.
      $page.variables.isExporting = true;

      try {
        // Prefer the filtered view bound to the table; fall back to the full set.
        const dpv = ($page.variables.estimationsDPV && $page.variables.estimationsDPV.instance) || null;
        const result = await $page.functions.getEstimationsExportData(
          dpv, $page.variables.allEstimations, $page.variables.rateCardsRaw);

        if (!result || !result.data || !result.data.length) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Nothing to Export',
            message: 'There are no estimations to export.',
            type: 'warning',
            displayMode: 'transient'
          });
          return;
        }

        $page.functions.exportToCSV(result.data, result.fileName);

        await Actions.fireNotificationEvent(context, {
          summary: 'Export Complete',
          message: 'Exported ' + result.data.length + ' estimation' + (result.data.length === 1 ? '' : 's') + ' to CSV.',
          type: 'confirmation',
          displayMode: 'transient'
        });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Export Failed',
          message: (err && err.message) || 'Could not export the estimations.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isExporting = false;
      }
    }
  }

  return exportEstimationsChain;
});
