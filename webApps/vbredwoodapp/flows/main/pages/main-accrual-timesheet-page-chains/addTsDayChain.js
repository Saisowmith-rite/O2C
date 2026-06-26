/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Appends a blank editable day to the daily-lines grid. It is persisted
   * (as a POST) when the user clicks Save Lines.
   */
  class addTsDayChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var rows = ($page.variables.tsLines || []).slice();
      rows.push({ rowKey: 'N' + Date.now(), ts_line_id: null, entry_date: '', billable_hours: 0, non_billable_hours: 0, is_leave: 'N', remarks: '' });
      $page.variables.tsLines = rows;
      $page.variables.tsLinesADP.data = rows;
    }
  }

  return addTsDayChain;
});
