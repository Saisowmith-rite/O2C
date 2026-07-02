/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  const SYM = { USD: '$', INR: '₹', GBP: '£', EUR: '€' };

  function modelKeyOf(m) {
    if (!m) return 'tm';
    if (m === 'Capacity') return 'capacity';
    if (m === 'Milestone') return 'milestone';
    if (m === 'Volume') return 'volume';
    return 'tm'; // T&M / Labor / Labor / T&M
  }

  /**
   * Loads one accrual's detail from ORDS. The page is opened with a projectName,
   * so we resolve the accrual via the list, then pull header + per-resource lines
   * + milestone snapshot + BTG and map them onto the model-specific grids the
   * screen already binds to (mirrors the Redwood prototype: T&M / Capacity /
   * Milestone / Volume tabs).
   */
  class adLoadChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      const accrualId = $page.variables.accrualId;
      const name = $page.variables.projectName;

      function money(sym, n) {
        if (n === null || n === undefined) return '—';
        return sym + Number(n).toLocaleString('en-US');
      }

      // 1. Resolve the accrual by id (preferred) or fall back to project name.
      let header = null;
      try {
        if (accrualId != null) {
          const oneRes = await Actions.callRest(context, {
            endpoint: 'oc_accrual/getAccrualById',
            uriParams: { id: accrualId }
          });
          if (oneRes.ok) header = (oneRes.body.items || [])[0];
        } else {
          const listRes = await Actions.callRest(context, { endpoint: 'oc_accrual/getAccruals' });
          if (listRes.ok) {
            header = (listRes.body.items || []).find(function (r) { return r.project_name === name; });
          }
        }
      } catch (e) { /* handled below */ }

      if (!header) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Not found',
          message: 'No accrual found' + (name ? ' for ' + name : '') + '.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      const sym = SYM[header.currency_code] || '';
      const mm = ('0' + header.period_month).slice(-2);

      $page.variables.ad_accrualId = header.accrual_id;
      $page.variables.ad_accrualNumber = header.accrual_number || '';
      $page.variables.ad_projPk = header.project_id;
      $page.variables.ad_projName = header.project_name || name || '';
      $page.variables.ad_projNum = header.project_number;
      $page.variables.ad_contract = header.contract_number || '';
      $page.variables.ad_opp = header.opportunity_name || '';
      $page.variables.ad_client = header.customer_name || '';
      $page.variables.ad_currency = header.currency_code || '';
      $page.variables.ad_status = header.status || 'Draft';
      $page.variables.ad_month = header.period_year + '-' + mm;
      $page.variables.ad_periodYear = header.period_year;
      $page.variables.ad_periodMonth = header.period_month;
      $page.variables.ad_model = header.revenue_model || '';
      $page.variables.ad_modelKey = modelKeyOf(header.revenue_model);
      $page.variables.ad_calcRev = money(sym, header.total_calc_revenue);
      $page.variables.ad_milestoneRev = money(sym, header.total_milestone_revenue);
      // Capacity revenue-source radio: reflect the stored basis so reopening a
      // saved accrual shows the choice that was persisted (defaults to Time).
      $page.variables.capRevSource =
        (String(header.revenue_source || '').toUpperCase() === 'MILESTONE') ? 'milestone' : 'time';
      $page.variables.ad_pageTitle = 'Accrual Detail — ' +
        (header.accrual_number ? header.accrual_number + ' · ' : '') + ($page.variables.ad_projName);

      // 2. Per-resource lines -> all four model grids.
      let lines = [];
      try {
        const linesRes = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getAccrualLines',
          uriParams: { id: header.accrual_id }
        });
        if (linesRes.ok) lines = linesRes.body.items || [];
      } catch (e) { lines = []; }

      // If a non-Confirmed accrual has no lines yet, (re)generate from the
      // current Submitted/Approved timesheets so they flow in without having to
      // re-run "Create Accrual". Applies to every model. Confirmed accruals are
      // locked and never refreshed. Only runs when empty, so it never wipes
      // lines that already exist (e.g. saved Capacity adjustments).
      if (lines.length === 0 && (header.status || 'Draft') !== 'Confirmed') {
        try {
          var actor = ($application && $application.variables && $application.variables.currentEmail) || 'SYSTEM';
          const genRes = await Actions.callRest(context, {
            endpoint: 'oc_accrual/generateAccrual',
            body: {
              projectId: header.project_id, periodYear: header.period_year,
              periodMonth: header.period_month, createdBy: actor
            }
          });
          if (genRes && genRes.ok) {
            const reRes = await Actions.callRest(context, {
              endpoint: 'oc_accrual/getAccrualLines',
              uriParams: { id: header.accrual_id }
            });
            if (reRes.ok) lines = reRes.body.items || [];
          }
        } catch (e) { /* keep whatever we have */ }
      }

      $page.variables.ad_resources = lines.length;

      const tmRows = lines.map(function (r) {
        return {
          emp_id: r.employee_id, emp: r.employee_name, cap_type: r.cap_type, cap_hrs: r.cap_hours,
          total_ts: r.total_ts_hours, billable: r.billable_hours, nonbill: r.non_billable_hours,
          role: r.client_role, country: r.country,
          rate_disp: money(sym, r.bill_rate_per_hr), calc_rev: money(sym, r.calculated_revenue)
        };
      });
      $page.variables.tmRowsADP.data = tmRows;
      // Plain array kept for the structured PDF export (adExportPdfChain).
      $page.variables.ad_lines = tmRows;

      // T&M tab footer total — sum of per-resource calculated revenue
      // (Billable × Rate when the stored value is absent). Was never set, so the
      // "Total Calculated Revenue" footer rendered blank.
      var tmTotal = lines.reduce(function (s, r) {
        var v = (r.calculated_revenue != null && r.calculated_revenue !== '')
          ? Number(r.calculated_revenue)
          : (Number(r.billable_hours) || 0) * (Number(r.bill_rate_per_hr) || 0);
        return s + (isNaN(v) ? 0 : v);
      }, 0);
      $page.variables.tmTotalDisplay = money(sym, tmTotal);

      const capRows = lines.map(function (r) {
        var bil = Number(r.billable_hours) || 0;
        var nb  = Number(r.non_billable_hours) || 0;
        return {
          line_id: r.accrual_line_id,
          emp_id: r.employee_id, emp: r.employee_name, cap_type: r.cap_type, cap_hrs: r.cap_hours,
          total_ts: r.total_ts_hours, billable: bil, nonbill: nb,
          // Fixed monthly total — adjusting Billable vs Non-Billable must keep this constant.
          total: bil + nb,
          role: r.client_role, rate: r.bill_rate_per_hr
        };
      });
      $page.variables.capRows = capRows;
      $page.variables.capRowsADP.data = capRows;

      $page.variables.msRowsADP.data = lines.map(function (r) {
        // P×Q revenue per resource = Billable Hrs × Bill Rate/hr. Fall back to
        // this when the server doesn't return a stored pq_revenue (the Calculated
        // Revenue total is this same product summed across resources).
        var pq = (r.pq_revenue != null && r.pq_revenue !== '')
          ? Number(r.pq_revenue)
          : (Number(r.billable_hours) || 0) * (Number(r.bill_rate_per_hr) || 0);
        return {
          emp_id: r.employee_id, emp: r.employee_name, cap_type: r.cap_type, cap_hrs: r.cap_hours,
          total_ts: r.total_ts_hours, billable: r.billable_hours, nonbill: r.non_billable_hours,
          role: r.client_role, rate_disp: money(sym, r.bill_rate_per_hr), pq_rev: money(sym, pq)
        };
      });

      $page.variables.volRowsADP.data = lines.map(function (r) {
        return {
          emp_id: r.employee_id, emp: r.employee_name, total_ts: r.total_ts_hours, billable: r.billable_hours,
          role: r.client_role, tier: r.volume_tier, eff_rate: money(sym, r.effective_rate),
          vol_rev: money(sym, r.volume_revenue)
        };
      });

      // 3. Milestone snapshot (Milestone / Capacity models).
      //    A milestone becomes billable ON OR AFTER its due date (i.e. the accrual
      //    month is >= the due month), whether that due month is past or current.
      //    Once billed/confirmed it is locked. States:
      //      - 'billed' → already confirmed: checked + locked
      //      - 'due'    → on/after due date, not yet billed: PM may confirm this month
      //      - 'future' → before the due date: shown but locked (cannot bill yet)
      function dueYM(s) {
        if (!s) return null;
        var str = String(s);
        if (/^\d{4}-\d{2}-\d{2}/.test(str)) {
          return { y: parseInt(str.substring(0, 4), 10), m: parseInt(str.substring(5, 7), 10) };
        }
        var d = new Date(str);
        return isNaN(d.getTime()) ? null : { y: d.getFullYear(), m: d.getMonth() + 1 };
      }
      try {
        const msRes = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getAccrualMilestones',
          uriParams: { id: header.accrual_id }
        });
        if (msRes.ok) {
          // Coerce to numbers — ORDS may return these as strings, and the
          // due-date comparison below uses strict === against parseInt values.
          // Without this, "2026" !== 2026 makes every milestone resolve to
          // 'future' (Confirm checkbox disabled even for due-this-month rows).
          var py = Number(header.period_year), pmo = Number(header.period_month);
          var msList = (msRes.body.items || []).map(function (m) {
            var ym = dueYM(m.due_date);
            // Already billed/confirmed (in this or any prior month) → locked.
            var billed = (m.is_billed === 'Y') || !!m.billed_on ||
                         (String(m.accrual_status || '').toLowerCase() === 'billed');
            // Due reached when the accrual month is on/after the milestone's due month.
            var dueReached = !!ym && (py > ym.y || (py === ym.y && pmo >= ym.m));
            var state = billed ? 'billed' : (dueReached ? 'due' : 'future');
            return {
              milestone_id: m.milestone_id,
              name: m.milestone_name,
              due: m.due_date,
              amount: money(sym, m.amount),
              amount_num: Number(m.amount) || 0,
              billed: billed ? 'Yes' : 'No',
              confirm_state: state,
              status_label: state === 'billed' ? 'Billed' :
                            state === 'due'    ? 'Due — confirm this month' : 'Upcoming',
              confirmArr: billed ? ['yes'] : [],
              // Billing confirmation date (when the milestone was confirmed).
              confirm_date: (m.confirmed_on || m.billed_on || '') ? String(m.confirmed_on || m.billed_on).substring(0, 10) : ''
            };
          });
          $page.variables.msMilestones = msList;
          $page.variables.msMilestonesADP.data = msList;
        }
      } catch (e) { /* leave empty */ }

      // 4. Balance to Go (Milestone model).
      try {
        const btgRes = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getAccrualBtg',
          uriParams: { id: header.accrual_id }
        });
        if (btgRes.ok && (btgRes.body.items || []).length) {
          const b = btgRes.body.items[0];
          $page.variables.ad_btgTotal = b.total_effort_hrs;
          $page.variables.ad_btgToGo = b.effort_to_go_hrs;
          $page.variables.msPmConfirm = b.pm_confirmation_note || '';
        }
      } catch (e) { /* leave defaults */ }

      // 5. Balance to Go (BTG) table — 5 rows × Total Hours / Cost / Revenue.
      //    Estimate rows come from Estimation Lite (month-by-month efforts, cost/hr,
      //    rate/hr) for the same project, split around the accrual month:
      //      Estimated till previous month = Σ months before the accrual month
      //      Current Month-estimate        = the accrual month
      //      Balance estimate              = Σ months after the accrual month (to-go)
      //    Actual rows come from timesheet hours (current month from the accrual
      //    lines, prior months from getAccrualsByProject) costed at the ESTIMATED
      //    cost/hr & rate/hr (BRD). Actual cells are flagged when they differ from
      //    the matching estimate so the UI can highlight the variance.
      {
        const DASH = '—';
        function num(n) {
          if (n === null || n === undefined || n === '') return DASH;
          return Number(Math.round(n)).toLocaleString('en-US');
        }
        function ne(a, b) { return Math.round(Number(a) || 0) !== Math.round(Number(b) || 0); }
        var bpy = Number(header.period_year), bpm = Number(header.period_month);

        // Current month ACTUAL hours = total timesheet hours from the accrual lines.
        var curActualHrs = 0, haveActual = false;
        lines.forEach(function (r) {
          if (r.total_ts_hours != null) { curActualHrs += Number(r.total_ts_hours) || 0; haveActual = true; }
        });

        // Prior months' ACTUAL hours = Σ total_hours of this project's accruals for
        // periods before the accrual month (migrations/62 adds total_hours).
        var prevActualHrs = 0, haveActualPrev = false;
        try {
          if (header.project_id != null) {
            const byProjRes = await Actions.callRest(context, {
              endpoint: 'oc_accrual/getAccrualsByProject',
              uriParams: { projectId: header.project_id }
            });
            if (byProjRes.ok) {
              haveActualPrev = true;
              ((byProjRes.body && byProjRes.body.items) || []).forEach(function (a) {
                var y = Number(a.period_year), mo = Number(a.period_month);
                if (y < bpy || (y === bpy && mo < bpm)) prevActualHrs += Number(a.total_hours) || 0;
              });
            }
          }
        } catch (e) { /* no prior actuals → row stays blank */ }

        // Estimate rows from Estimation Lite, matched to this project by name.
        var estPrev = { h: 0, c: 0, r: 0 }, estCur = { h: 0, c: 0, r: 0 }, estBal = { h: 0, c: 0, r: 0 };
        var curCostPerHr = 0, curRatePerHr = 0;   // estimated rates (same across months)
        var haveEst = false, estLiteStatus = '';
        try {
          var ORDS_BASE = $application && $application.variables && $application.variables.ordsBaseUrl;
          var projName = String(header.project_name || '').toLowerCase();
          if (ORDS_BASE && projName) {
            var listResp = await fetch(ORDS_BASE + '/oc/estlite/estimations?nocache=' + header.accrual_id,
              { credentials: 'include', headers: { 'Accept': 'application/json' } });
            if (listResp.ok) {
              var listBody = await listResp.json();
              var match = ((listBody && listBody.items) || []).find(function (r) {
                return String(r.project_name || '').toLowerCase() === projName;
              });
              if (match && match.ref) {
                var detResp = await fetch(ORDS_BASE + '/oc/estlite/estimations/' + encodeURIComponent(match.ref),
                  { credentials: 'include', headers: { 'Accept': 'application/json' } });
                if (detResp.ok) {
                  var detBody = await detResp.json();
                  estLiteStatus = (detBody.header && detBody.header.status) || '';
                  ((detBody && detBody.months) || []).forEach(function (mm) {
                    var y = Number(mm.periodYear), mo = Number(mm.periodMonth);
                    var eff = Number(mm.efforts) || 0;
                    var cost = eff * (Number(mm.costPerHr) || 0);
                    var rev  = eff * (Number(mm.ratePerHr) || 0);
                    var bucket = (y < bpy || (y === bpy && mo < bpm)) ? estPrev
                               : (y === bpy && mo === bpm)            ? estCur
                               :                                        estBal;
                    bucket.h += eff; bucket.c += cost; bucket.r += rev;
                    if (y === bpy && mo === bpm) { curCostPerHr = Number(mm.costPerHr) || 0; curRatePerHr = Number(mm.ratePerHr) || 0; }
                    haveEst = true;
                  });
                }
              }
            }
          }
        } catch (e) { /* leave estimate rows blank on any failure */ }

        // Expose the estimation approval state so Confirm can be gated (BRD).
        $page.variables.ad_estLiteStatus   = estLiteStatus;
        $page.variables.ad_estLiteApproved = (String(estLiteStatus).toLowerCase() === 'approved');

        function eH(v) { return haveEst ? num(v) : DASH; }
        function eM(v) { return haveEst ? money(sym, Math.round(v)) : DASH; }

        // Actual-till-previous & current-actual numeric values (est rates on actual hrs).
        var apCost = prevActualHrs * curCostPerHr, apRev = prevActualHrs * curRatePerHr;
        var caCost = curActualHrs * curCostPerHr,  caRev = curActualHrs * curRatePerHr;

        $page.variables.btgRowsADP.data = [
          { label: 'Estimated till previous month', strong: false,
            hours: eH(estPrev.h), cost: eM(estPrev.c), revenue: eM(estPrev.r) },
          { label: 'Actual till previous month',    strong: false,
            hours:   haveActualPrev ? num(prevActualHrs) : DASH,
            cost:    (haveActualPrev && curCostPerHr) ? money(sym, Math.round(apCost)) : DASH,
            revenue: (haveActualPrev && curRatePerHr) ? money(sym, Math.round(apRev)) : DASH,
            hoursVar: haveActualPrev && haveEst && ne(prevActualHrs, estPrev.h),
            costVar:  haveActualPrev && haveEst && curCostPerHr && ne(apCost, estPrev.c),
            revVar:   haveActualPrev && haveEst && curRatePerHr && ne(apRev, estPrev.r) },
          { label: 'Current Month-estimate',        strong: false,
            hours: eH(estCur.h), cost: eM(estCur.c), revenue: eM(estCur.r) },
          { label: 'Current Month-actual',          strong: false,
            // BRD: actual cost = actual hours × estimated cost/hr;
            //      actual revenue = actual hours × estimated rate/hr.
            hours:   haveActual ? num(curActualHrs) : DASH,
            cost:    (haveActual && curCostPerHr) ? money(sym, Math.round(caCost)) : DASH,
            revenue: (haveActual && curRatePerHr) ? money(sym, Math.round(caRev)) : DASH,
            hoursVar: haveActual && haveEst && ne(curActualHrs, estCur.h),
            costVar:  haveActual && haveEst && curCostPerHr && ne(caCost, estCur.c),
            revVar:   haveActual && haveEst && curRatePerHr && ne(caRev, estCur.r) },
          { label: 'Balance estimate',              strong: true,
            hours: eH(estBal.h), cost: eM(estBal.c), revenue: eM(estBal.r) }
        ];
      }

      await Actions.callChain(context, { chain: 'capRecalcChain' });

      // 6. Volume Revenue Generation — load the rate card's volume lines so the
      //    PM can enter actual volumes for the month (overrides the P×Q view).
      //    Also load the same submitted monthly timesheet shown on the Accrual
      //    Timesheet page so the Volume detail's Timesheet tab mirrors it.
      if ($page.variables.ad_modelKey === 'volume') {
        await Actions.callChain(context, { chain: 'loadVolGenChain' });
        await Actions.callChain(context, { chain: 'loadAccrualTimesheetChain' });
      }
    }
  }

  return adLoadChain;
});
