/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  function pad(n) { return (n < 10 ? '0' : '') + n; }
  function num(v) { var n = parseFloat(v); return isNaN(n) ? 0 : n; }
  function iso(d) { return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()); }
  var MON = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  function pretty(s) {
    if (!s) return '';
    var p = String(s).substring(0, 10).split('-');
    return p.length === 3 ? (p[2] + '-' + MON[parseInt(p[1], 10) - 1] + '-' + p[0]) : s;
  }
  function fmtBill(s) {
    if (!s) return '';
    var t = String(s).toLowerCase().replace(/[\s-]/g, '_');
    if (t === 'billable') return 'Billable';
    if (t === 'non_billable') return 'Non-Billable';
    return s;
  }

  /**
   * Loads a single resource's timesheet hours from RitePulse for the selected
   * date range and renders the task-level rows + summary totals.
   *
   *   RitePulse: GET /api/revenue/multiple?filter=timesheet_date_filter
   *                   &project_code=<code>&from_date=<f>&to_date=<t>&employee_id=<id>
   *
   * Display-only — no DB writes (the main Timesheet page owns Sync Time / persistence).
   * CORS caveat applies (see docs/ritepulse_resource_sync_mapping.md).
   */
  class loadTsDetailChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var RP_BASE = 'https://ritepulse-dev.rite.digital/api/revenue/multiple';

      var projCode = $page.variables.projectCode;
      var empId    = $page.variables.employeeId;
      var sym      = $page.variables.currencySym || '';
      var rate     = num($page.variables.billRate);
      // Prefer the resource's allocation billing status (passed from the timesheet);
      // the RitePulse-derived value below is only a fallback.
      $page.variables.tsdResBillStatus = fmtBill($page.variables.billingStatus) || '';

      // ----- Resolve the date range -----
      var now = new Date();
      var fromD, toD;
      // Default: the whole month carried from the monthly timesheet page. The
      // preset-based Date Range picker is only used when the filter is shown
      // (tsdShowFilter), which stays wired up but hidden for now.
      var monthLabel = '';
      if (!$page.variables.tsdShowFilter) {
        var y = parseInt($page.variables.year, 10);
        var m = parseInt($page.variables.month, 10); // 1-12
        if (isNaN(y)) y = now.getFullYear();
        if (isNaN(m) || m < 1 || m > 12) m = now.getMonth() + 1;
        fromD = new Date(y, m - 1, 1);
        toD = new Date(y, m, 0); // last calendar day of the selected month
        monthLabel = MON[m - 1] + ' ' + y;
      } else {
      // ----- Resolve the date range from the preset -----
      var preset = $page.variables.tsdPreset || 'thisMonth';

      if (preset === 'thisMonth') {
        fromD = new Date(now.getFullYear(), now.getMonth(), 1);
        toD = now;
      } else if (preset === 'lastMonth') {
        fromD = new Date(now.getFullYear(), now.getMonth() - 1, 1);
        toD = new Date(now.getFullYear(), now.getMonth(), 0);
      } else if (preset === 'last3') {
        fromD = new Date(now.getFullYear(), now.getMonth() - 3, now.getDate());
        toD = now;
      } else if (preset === 'last6') {
        fromD = new Date(now.getFullYear(), now.getMonth() - 6, now.getDate());
        toD = now;
      } else if (preset === 'thisYear') {
        fromD = new Date(now.getFullYear(), 0, 1);
        toD = now;
      } else if (preset === 'projectToDate') {
        var ps = String($page.variables.projStart || '').substring(0, 10);
        fromD = ps ? new Date(ps + 'T00:00:00') : new Date(now.getFullYear(), 0, 1);
        toD = now;
      } else { // custom
        var cf = String($page.variables.tsdFrom || '').substring(0, 10);
        var ct = String($page.variables.tsdTo || '').substring(0, 10);
        if (!cf || !ct) {
          // Wait for the user to pick both dates and hit Apply.
          $page.variables.tsdRangeLabel = 'Pick a From and To date, then Apply.';
          return;
        }
        fromD = new Date(cf + 'T00:00:00');
        toD = new Date(ct + 'T00:00:00');
      }
      } // end preset branch (tsdShowFilter)

      // Clamp every range to the project's own start/end — never show dates
      // before the project started or after it ended.
      var psStr = String($page.variables.projStart || '').substring(0, 10);
      var peStr = String($page.variables.projEnd || '').substring(0, 10);
      if (psStr) { var psD = new Date(psStr + 'T00:00:00'); if (fromD < psD) fromD = psD; }
      if (peStr) { var peD = new Date(peStr + 'T00:00:00'); if (toD > peD) toD = peD; }
      if (fromD > toD) {
        $page.variables.tsdLinesADP.data = [];
        $page.variables.tsdLines = [];
        $page.variables.tsdTotBill = 0;
        $page.variables.tsdTotNonBill = 0;
        $page.variables.tsdTotLeave = 0;
        $page.variables.tsdTotRevenue = (sym || '') + '0';
        $page.variables.tsdRangeLabel = 'Selected range is outside the project dates.';
        return;
      }

      var fromIso = iso(fromD);
      var toIso = iso(toD);
      $page.variables.tsdFrom = fromIso;
      $page.variables.tsdTo = toIso;
      $page.variables.tsdRangeLabel = monthLabel || (pretty(fromIso) + ' – ' + pretty(toIso));

      if (!projCode || !empId) {
        $page.variables.tsdLinesADP.data = [];
        $page.variables.tsdLines = [];
        $page.variables.tsdTotBill = 0;
        $page.variables.tsdTotNonBill = 0;
        $page.variables.tsdTotLeave = 0;
        $page.variables.tsdTotRevenue = sym + '0';
        return;
      }

      $page.variables.tsdLoading = true;
      try {
        // time_sheet_temperary returns per-task rows (task_name, billing_status,
        // resource_billable_status); the date range is applied client-side since
        // this filter returns every date for the project.
        var url = RP_BASE + '?filter=time_sheet_temperary&project_code=' + encodeURIComponent(projCode) +
                  '&employee_id=' + encodeURIComponent(empId);
        var resp = await fetch(url, { method: 'GET', headers: { 'Accept': 'application/json' } });

        if (resp.status === 404) {
          $page.variables.tsdLinesADP.data = [];
          $page.variables.tsdLines = [];
          $page.variables.tsdTotBill = 0;
          $page.variables.tsdTotNonBill = 0;
          $page.variables.tsdTotLeave = 0;
          $page.variables.tsdTotRevenue = sym + '0';
          await Actions.fireNotificationEvent(context, {
            summary: 'Project not found',
            message: 'Project details not found in your Project Management System.',
            type: 'warning', displayMode: 'transient'
          });
          return;
        }
        if (!resp.ok) throw new Error('RitePulse HTTP ' + resp.status);

        var data = await resp.json();
        var rows = Array.isArray(data) ? data : [];

        // Aggregate the task-level RitePulse rows into one row per day, keeping
        // the individual tasks for that day in a `tasks` array (shown via the
        // Details icon in the Actions column).
        var totB = 0, totN = 0, totL = 0, totRev = 0;
        var resBill = '';
        var byDate = {};
        rows
          .filter(function (r) {
            if (String(r.employee_id) !== String(empId)) return false;
            var d = String(r.date_field || '').substring(0, 10);
            return d >= fromIso && d <= toIso;
          })
          .forEach(function (r) {
            var b = num(r.billable_hours), n = num(r.non_billable_hours), l = num(r.leave);
            var rRate = r.bill_rate_per_hr != null ? num(r.bill_rate_per_hr) : rate;
            totB += b; totN += n; totL += l; totRev += b * rRate;
            // Resource (header-level) billable status — constant per employee.
            if (!resBill && r.resource_billable_status) resBill = r.resource_billable_status;
            var d = String(r.date_field || '').substring(0, 10);
            if (!byDate[d]) byDate[d] = { bill: 0, nonbill: 0, leave: 0, statuses: {}, tasks: [] };
            var g = byDate[d];
            g.bill += b; g.nonbill += n; g.leave += l;
            if (r.billing_status) g.statuses[r.billing_status] = true;
            g.tasks.push({
              rowKey: d + '|' + g.tasks.length,
              task_name: r.task_name || '—',
              // Per-task line billing status (billable / non_billable).
              billing_status: fmtBill(r.billing_status) || '—',
              billable_hours: b,
              non_billable_hours: n,
              leave: l
            });
          });

        var out = Object.keys(byDate).sort().map(function (d) {
          var g = byDate[d];
          var st = Object.keys(g.statuses);
          return {
            rowKey: d,
            entry_date: pretty(d),
            billing_status: st.length === 1 ? fmtBill(st[0]) : (st.length > 1 ? 'Mixed' : ''),
            billable_hours: g.bill,
            non_billable_hours: g.nonbill,
            leave: g.leave,
            tasks: g.tasks
          };
        });

        $page.variables.tsdResBillStatus = fmtBill($page.variables.billingStatus) || fmtBill(resBill);

        $page.variables.tsdLines = out;
        $page.variables.tsdLinesADP.data = out;
        $page.variables.tsdTotBill = totB;
        $page.variables.tsdTotNonBill = totN;
        $page.variables.tsdTotLeave = totL;
        $page.variables.tsdTotRevenue = sym + (Math.round(totRev)).toLocaleString('en-US');

        if (out.length === 0) {
          $page.variables.tsdRangeLabel = (monthLabel || (pretty(fromIso) + ' – ' + pretty(toIso))) + ' · no hours';
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        $page.variables.tsdLinesADP.data = [];
        $page.variables.tsdLines = [];
        $page.variables.tsdTotBill = 0;
        $page.variables.tsdTotNonBill = 0;
        $page.variables.tsdTotLeave = 0;
        $page.variables.tsdTotRevenue = sym + '0';
        await Actions.fireNotificationEvent(context, {
          summary: 'Timesheet load failed',
          message: err.message || 'Could not fetch timesheet from RitePulse.',
          type: 'error', displayMode: 'transient'
        });
      } finally {
        $page.variables.tsdLoading = false;
      }
    }
  }

  return loadTsDetailChain;
});
