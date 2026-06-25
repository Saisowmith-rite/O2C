/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Loads the daily timesheet lines for the currently-viewed header
   * (GET timesheet/lines/:headerId) into the editable tsLines array + ADP.
   */
  class loadTsLinesChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var headerId = $page.variables.tsViewHeaderId;
      if (!headerId) { $page.variables.tsLines = []; $page.variables.tsLinesADP.data = []; return; }

      try {
        const resp = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getTimesheetLines',
          uriParams: { headerId: headerId }
        });
        var items = (resp.ok && resp.body.items) ? resp.body.items : [];
        var rows = items.map(function (r) {
          return {
            rowKey: 'L' + r.ts_line_id,
            ts_line_id: r.ts_line_id,
            entry_date: r.entry_date,
            billable_hours: r.billable_hours,
            non_billable_hours: r.non_billable_hours,
            is_leave: r.is_leave,
            remarks: r.remarks
          };
        });
        $page.variables.tsLines = rows;
        $page.variables.tsLinesADP.data = rows;
      } catch (err) {
        if (err.name === 'AbortError') return;
        $page.variables.tsLines = [];
        $page.variables.tsLinesADP.data = [];
      }
    }
  }

  return loadTsLinesChain;
});
