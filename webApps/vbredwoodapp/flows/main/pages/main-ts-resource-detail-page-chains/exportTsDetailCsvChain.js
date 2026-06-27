/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  // Wrap a CSV field — quote it and escape embedded quotes.
  function q(v) {
    var s = (v == null) ? '' : String(v);
    return '"' + s.replace(/"/g, '""') + '"';
  }
  function hrs(v) { var n = parseFloat(v); return isNaN(n) ? '0' : (Math.round(n * 10) / 10).toString(); }
  function safe(s) { return String(s || '').replace(/[^A-Za-z0-9._-]+/g, '_'); }

  /**
   * Downloads the currently-filtered resource timesheet rows as a CSV file.
   * Client-side only — builds a Blob from $variables.tsdLines and triggers a
   * browser download; no server round-trip.
   */
  class exportTsDetailCsvChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var rows = $page.variables.tsdLines || [];

      if (!rows.length) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Nothing to export',
          message: 'There are no timesheet rows for the selected range.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var header = ['Date', 'Task', 'Billing Status', 'Billable Hrs', 'Non-Billable Hrs', 'Leave Hrs'];
      var lines = [header.map(q).join(',')];
      rows.forEach(function (r) {
        lines.push([
          q(r.entry_date), q(r.task_name), q(r.billing_status),
          q(hrs(r.billable_hours)), q(hrs(r.non_billable_hours)), q(hrs(r.leave))
        ].join(','));
      });
      var csv = '﻿' + lines.join('\r\n');

      var emp  = safe($page.variables.employeeName || 'resource');
      var from = String($page.variables.tsdFrom || '').substring(0, 10);
      var to   = String($page.variables.tsdTo || '').substring(0, 10);
      var fname = 'timesheet_' + emp + '_' + from + '_to_' + to + '.csv';

      try {
        var blob = new Blob([csv], { type: 'text/csv;charset=utf-8;' });
        var url = URL.createObjectURL(blob);
        var a = document.createElement('a');
        a.href = url;
        a.download = fname;
        document.body.appendChild(a);
        a.click();
        document.body.removeChild(a);
        setTimeout(function () { URL.revokeObjectURL(url); }, 1500);
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Export failed',
          message: err.message || 'Could not generate the CSV file.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return exportTsDetailCsvChain;
});
