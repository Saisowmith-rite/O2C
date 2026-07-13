/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  const SYM = { USD: '$', INR: '₹', GBP: '£', EUR: '€' };

  /**
   * "View Timesheet" on a T&M accrual row — opens the per-resource Resource
   * Timesheet screen (main-ts-resource-detail) for the clicked employee, NOT the
   * monthly capture Timesheet page. The employee's monthly timesheet header is
   * resolved first (same getTimesheetHeaders source the Timesheet page uses) so
   * the detail screen gets the full context: header id, lock status, billing
   * status, client role and bill rate.
   */
  class viewTimesheetChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      var empId   = $page.variables.adViewEmpId;
      var empName = $page.variables.adViewEmp || '';
      var projPk  = $page.variables.ad_projPk;
      var yr      = $page.variables.ad_periodYear;
      var mo      = $page.variables.ad_periodMonth;

      // Resolve this employee's monthly timesheet header row.
      var row = null;
      try {
        const resp = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getTimesheetHeaders',
          uriParams: { projectId: projPk, year: yr, month: mo },
          queryParams: { nocache: Date.now() }
        });
        var items = (resp.ok && resp.body.items) ? resp.body.items : [];
        row = items.find(function (r) { return String(r.employee_id) === String(empId); }) || null;
      } catch (e) { /* fall back to the accrual row's context below */ }

      // Back-navigation context: the Resource Timesheet's "Back to Timesheet"
      // goes to the Timesheet page, whose own Back returns to this accrual.
      $application.variables.activeNav = 'main-accrual-timesheet';
      $application.variables.tsBackOrigin = 'accrual';
      $application.variables.tsBackAccrualId =
        $page.variables.ad_accrualId != null ? $page.variables.ad_accrualId : $page.variables.accrualId;

      await Actions.navigateToPage(context, {
        page: 'main-ts-resource-detail',
        params: {
          projectCode:  $page.variables.ad_projNum,
          projectName:  $page.variables.ad_projName,
          year:         yr,
          month:        mo,
          revenueModel: $page.variables.ad_model,
          // "submitted" = locked (no edit / no submit) for Submitted and Approved;
          // editable only while Draft or Rejected — same rules as navTsDetailChain.
          submitted:    !!row && (row.status === 'Submitted' || row.status === 'Approved'),
          editable:     !!row && (row.status === 'Draft' || row.status === 'Rejected'),
          employeeId:   empId != null ? String(empId) : '',
          employeeName: (row && row.employee_name) || empName,
          billingStatus: (row && row.billing_status) || '',
          clientRole:   (row && row.client_role) || '',
          billRate:     (row && row.bill_rate_per_hr != null) ? Number(row.bill_rate_per_hr) : 0,
          currency:     $page.variables.ad_currency,
          currencySym:  SYM[$page.variables.ad_currency] || '',
          employeeHeaderId: (row && row.ts_header_id != null) ? Number(row.ts_header_id) : null
        }
      });
    }
  }

  return viewTimesheetChain;
});
