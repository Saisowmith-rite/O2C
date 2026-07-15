/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * View → opens the per-resource Timesheet Detail screen for the selected
   * employee, passing the project + employee context so that page can pull
   * RitePulse hours for any chosen date range.
   */
  class navTsDetailChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var emp = $page.variables.tsViewEmp || '';
      var row = ($page.variables.tsRows || []).find(function (r) { return r.emp === emp; });
      if (!row) return;

      await Actions.navigateToPage(context, {
        page: 'main-ts-resource-detail',
        params: {
          projectCode:  $page.variables.ts_projId,
          projectName:  $page.variables.selectedProjectName,
          // Carry the period so Back can restore the same month's timesheet.
          year:         $page.variables.tsYear,
          month:        $page.variables.tsMonth,
          revenueModel: $page.variables.ts_model,
          // "submitted" = locked (no edit / no submit) for Submitted and Approved.
          submitted:    (row.status === 'Submitted' || row.status === 'Approved'),
          // Rule: day-level hours are editable while Draft (until submitted) or after
          // the approver rejects it (Rejected).
          editable:     (row.status === 'Draft' || row.status === 'Rejected'),
          employeeId:   row.emp_id != null ? String(row.emp_id) : '',
          employeeName: row.emp,
          // Resource billing status from Resource Allocation (via the timesheet header).
          billingStatus: row.billing || '',
          clientRole:   row.role || '',
          billRate:     row.rate_num != null ? Number(row.rate_num) : 0,
          currency:     $page.variables.ts_currency,
          currencySym:  $page.variables.tsCurrencySym,
          projStart:    $page.variables.ts_start,
          projEnd:      $page.variables.ts_end,
          employeeHeaderId: row.ts_header_id != null ? Number(row.ts_header_id) : null
        }
      });
    }
  }

  return navTsDetailChain;
});
