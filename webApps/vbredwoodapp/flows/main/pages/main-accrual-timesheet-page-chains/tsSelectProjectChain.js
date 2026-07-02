/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  const SYM = { USD: '$', INR: '₹', GBP: '£', EUR: '€' };
  const MON = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  const MONTH_LABELS = ['January','February','March','April','May','June',
    'July','August','September','October','November','December'];

  /** Parse a project start/end date into { y, m } (m = 1-12). Handles ISO
   *  (2026-06-01) and dd-Mon-yyyy (01-Jun-2026); falls back to Date parsing. */
  function parseYM(s) {
    if (!s) return null;
    var str = String(s).trim();
    var iso = str.match(/^(\d{4})-(\d{2})-(\d{2})/);
    if (iso) return { y: parseInt(iso[1], 10), m: parseInt(iso[2], 10) };
    var dmy = str.match(/^(\d{1,2})-([A-Za-z]{3})-(\d{4})/);
    if (dmy) {
      var key = dmy[2].charAt(0).toUpperCase() + dmy[2].substring(1, 3).toLowerCase();
      var mi = MON.indexOf(key);
      if (mi >= 0) return { y: parseInt(dmy[3], 10), m: mi + 1 };
    }
    var d = new Date(str);
    return isNaN(d.getTime()) ? null : { y: d.getFullYear(), m: d.getMonth() + 1 };
  }

  /**
   * Sets the timesheet header from the live project lookup and loads the
   * monthly timesheet headers for the selected period from ORDS
   * (oc.accrual / OC_TIMESHEET_HEADER). DB columns are mapped onto tsRowType.
   */
  class tsSelectProjectChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var name = $page.variables.selectedProjectName;
      var p = ($page.variables.tsProjectsMap || {})[name];

      if (!p) {
        $page.variables.tsRowsADP.data = [];
        $page.variables.tsRows = [];
        $page.variables.tsTotalDisplay = '';
        $page.variables.tsLastSynced = '';
        $page.variables.tsPeriodStatus = '';
        $page.variables.tsEditMode = true;
        return;
      }

      $page.variables.ts_projId = p.id;
      $page.variables.ts_projPk = p.projPk;
      $page.variables.ts_client = p.client;
      $page.variables.ts_opp = p.opp;
      $page.variables.ts_model = p.model;
      $page.variables.ts_currency = p.currency;
      $page.variables.ts_start = p.start;
      $page.variables.ts_end = p.end;
      $page.variables.tsCurrencySym = SYM[p.currency] || '';

      // ----- Constrain the Month / Year filters to the project's start–end -----
      // Year options span [startYear .. endYear]; month options are limited to the
      // valid months for the selected year (so you can't pick a period outside the
      // project). The current selection is clamped into range before it's used.
      var startYM = parseYM($page.variables.ts_start);
      var endYM   = parseYM($page.variables.ts_end);
      if (startYM && endYM && (endYM.y > startYM.y || (endYM.y === startYM.y && endYM.m >= startYM.m))) {
        var selYear = $page.variables.tsYear;
        if (selYear < startYM.y) selYear = startYM.y;
        if (selYear > endYM.y) selYear = endYM.y;

        var years = [];
        for (var yy = startYM.y; yy <= endYM.y; yy++) years.push({ value: yy, label: String(yy) });
        $page.variables.yearOptionsADP.data = years;

        var loM = (selYear === startYM.y) ? startYM.m : 1;
        var hiM = (selYear === endYM.y)   ? endYM.m   : 12;
        var months = [];
        for (var mm = loM; mm <= hiM; mm++) months.push({ value: mm, label: MONTH_LABELS[mm - 1] });
        $page.variables.monthOptionsADP.data = months;

        var selMonth = $page.variables.tsMonth;
        if (selMonth < loM) selMonth = loM;
        if (selMonth > hiM) selMonth = hiM;

        // Assigned programmatically (updatedFrom !== 'internal') so this does not
        // re-fire tsReloadTrigger — no reload loop.
        $page.variables.tsYear = selYear;
        $page.variables.tsMonth = selMonth;
      }

      var yr = $page.variables.tsYear;
      var mo = $page.variables.tsMonth;
      // Month/year now live in the header filter, so the title only carries the project.
      $page.variables.tsToolbarTitle = 'Timesheet · ' + name;

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getTimesheetHeaders',
          uriParams: { projectId: p.projPk, year: yr, month: mo },
          queryParams: { nocache: Date.now() }
        });
        var items = (response.ok && response.body.items) ? response.body.items : [];
        // Period is "locked" once every row for the month is Submitted. The grid
        // shows read-only until the user clicks Edit Timesheet (tsEditMode).
        // Status / lock model (BRD a/b):
        //   Draft      → editable (not yet submitted)
        //   Submitted  → locked, awaiting approver (Approve / Reject)
        //   Approved   → locked, final
        //   Rejected   → editable again (approver sent it back)
        // Editing is allowed only for Draft / Rejected.
        var submittedCount = items.filter(function (r) { return r.status === 'Submitted'; }).length;
        var approvedCount  = items.filter(function (r) { return r.status === 'Approved'; }).length;
        var rejectedCount  = items.filter(function (r) { return r.status === 'Rejected'; }).length;
        var periodApproved  = items.length > 0 && approvedCount  === items.length;
        var periodSubmitted = items.length > 0 && submittedCount === items.length;
        var hasSubmitted    = submittedCount > 0;
        var status = periodApproved ? 'Approved'
          : periodSubmitted ? 'Submitted'
          : (rejectedCount > 0 ? 'Rejected' : (items.length ? 'Draft' : ''));
        $page.variables.tsPeriodStatus = status;
        // Approver can act whenever any row is still Submitted (awaiting decision).
        $page.variables.tsHasSubmitted = hasSubmitted;
        $page.variables.tsEditMode = !(status === 'Submitted' || status === 'Approved');

        /* Model-branched edit behaviour (BRD §4.4 / §4.5):
           - T&M       : aggregate is read-only; adjust at DAY level via "View".
           - Capacity  : Billable editable at MONTH level; Non-billable auto = total − billable
                         (total hours fixed); edits stay at the aggregate level.
           - Milestone : read-only (corrections deferred).
           - Volume    : read-only.
           Only Capacity allows an editable cell on this page. */
        var model = p.model || '';
        var isCapacity = (model === 'Capacity');
        $page.variables.tsCapacityModel = isCapacity;
        // Rule: editable while Draft (until submitted) or after the approver rejects
        // it (Rejected). Submitted and Approved are locked.
        $page.variables.tsBillableEditable = isCapacity && (status === 'Draft' || status === 'Rejected');
        $page.variables.tsEditHint =
          model === 'T&M'       ? 'T&M: hours are synced from Rite Pulse and adjusted at day level — use “View” on a row. The monthly total is read-only.' :
          isCapacity            ? 'Capacity: edit Billable Hrs at the month level. Non-Billable Hrs auto-adjust so the total stays fixed.' :
          model === 'Milestone' ? 'Milestone: timesheet is read-only; revenue is confirmed on the milestones.' :
          model === 'Volume'    ? 'Volume: timesheet is read-only; revenue comes from the volume model.' : '';

        var rows = items.map(function (r) {
          var bil = Number(r.billable_hours) || 0;
          var nb  = Number(r.non_billable_hours) || 0;
          return {
            ts_header_id: r.ts_header_id,
            status:   r.status,
            emp:      r.employee_name,
            emp_id:   r.employee_id,
            // Resource's billing status from the allocation (carried on the header).
            billing:  r.billing_status,
            role:     r.client_role,
            rate_num: r.bill_rate_per_hr,
            cap:      r.cap_hours,
            leave:    r.leave_hours,
            billable: r.billable_hours,
            nonbill:  r.non_billable_hours,
            // Fixed synced total for Capacity (billed + unbilled) — used to keep the
            // total constant while shifting hours between billable and non-billable.
            total:    bil + nb
          };
        });
        if (items.length && items[0].working_days != null) {
          $page.variables.tsWorkingDays = items[0].working_days;
        }
        // Last synced = most recent updated_on/created_on across the stored rows.
        var lastIso = '';
        items.forEach(function (r) { if (r.last_synced_on && r.last_synced_on > lastIso) lastIso = r.last_synced_on; });
        $page.variables.tsLastSynced = lastIso
          ? (lastIso.substring(8, 10) + '-' + MON[parseInt(lastIso.substring(5, 7), 10) - 1] + '-' +
             lastIso.substring(0, 4) + ' ' + lastIso.substring(11, 16))
          : '';
        if (rows.length) {
          // Populate: set the cell-value array first, then the row provider.
          $page.variables.tsRows = rows;
          $page.variables.tsRowsADP.data = rows;
        } else {
          // Clear: empty the row provider first (its removal render still reads
          // the valid tsRows), then empty tsRows — avoids the undefined-cell crash.
          $page.variables.tsRowsADP.data = [];
          $page.variables.tsRows = [];
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        $page.variables.tsRowsADP.data = [];
        $page.variables.tsRows = [];
        $page.variables.tsLastSynced = '';
      }

      await Actions.callChain(context, { chain: 'tsRecalcChain' });
    }
  }

  return tsSelectProjectChain;
});
