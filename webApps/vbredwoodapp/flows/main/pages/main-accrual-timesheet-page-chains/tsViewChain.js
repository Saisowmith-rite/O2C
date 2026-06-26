/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Opens the daily-timesheet drilldown for a resource: resolves the row's
   * ts_header_id, loads its daily lines from ORDS, and opens the dialog.
   */
  class tsViewChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var emp = $page.variables.tsViewEmp || '';
      var row = ($page.variables.tsRows || []).find(function (r) { return r.emp === emp; });

      if (!row || !row.ts_header_id) {
        await Actions.fireNotificationEvent(context, {
          summary: 'No timesheet yet',
          message: 'No saved timesheet exists for ' + (emp || 'this resource') + '. Use "Generate Timesheets" first.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      $page.variables.tsViewHeaderId = row.ts_header_id;
      $page.variables.tsViewTitle = 'Daily Timesheet — ' + emp;
      await Actions.callChain(context, { chain: 'loadTsLinesChain' });
      var dlg = document.getElementById('tsLinesDialog');
      if (dlg) dlg.open();
    }
  }

  return tsViewChain;
});
