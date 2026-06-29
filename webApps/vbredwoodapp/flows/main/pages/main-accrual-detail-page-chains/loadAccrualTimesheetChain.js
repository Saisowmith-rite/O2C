/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  const SYM = { USD: '$', INR: '₹', GBP: '£', EUR: '€' };
  function num(v) { return (v == null || v === '') ? 0 : (isNaN(Number(v)) ? 0 : Number(v)); }

  /**
   * Loads the SAME monthly timesheet that is captured/submitted on the
   * Accrual Timesheet page (OC_TIMESHEET_HEADER, via getTimesheetHeaders) for
   * this accrual's project + period, so the accrual detail's Timesheet tab
   * mirrors it row-for-row (Volume model, where revenue comes from the volume
   * model rather than the per-resource P×Q lines).
   */
  class loadAccrualTimesheetChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var sym = SYM[$page.variables.ad_currency] || '$';
      var projPk = $page.variables.ad_projPk;
      var yr = $page.variables.ad_periodYear;
      var mo = $page.variables.ad_periodMonth;

      function money(n) { return sym + (Math.round(num(n) * 100) / 100).toLocaleString('en-US'); }

      if (projPk == null || yr == null || mo == null) {
        $page.variables.adTsRows = [];
        $page.variables.adTsRowsADP.data = [];
        $page.variables.adTsTotalDisplay = '';
        return;
      }

      try {
        const resp = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getTimesheetHeaders',
          uriParams: { projectId: projPk, year: yr, month: mo },
          queryParams: { nocache: Date.now() }
        });
        var items = (resp.ok && resp.body.items) ? resp.body.items : [];
        var total = 0;
        var rows = items.map(function (r) {
          var rev = (r.revenue != null) ? num(r.revenue)
                  : num(r.billable_hours) * num(r.bill_rate_per_hr);
          total += rev;
          return {
            ts_header_id: r.ts_header_id,
            emp_id:   r.employee_id,
            emp:      r.employee_name,
            role:     r.client_role,
            rate_disp: money(r.bill_rate_per_hr),
            cap_hrs:  r.cap_hours,
            leave:    r.leave_hours,
            billable: r.billable_hours,
            nonbill:  r.non_billable_hours,
            total_ts: r.total_hours,
            status:   r.status,
            rev_disp: money(rev)
          };
        });
        $page.variables.adTsRows = rows;
        $page.variables.adTsRowsADP.data = rows;
        $page.variables.adTsTotalDisplay = money(total);
      } catch (e) {
        $page.variables.adTsRows = [];
        $page.variables.adTsRowsADP.data = [];
        $page.variables.adTsTotalDisplay = '';
      }
    }
  }

  return loadAccrualTimesheetChain;
});
