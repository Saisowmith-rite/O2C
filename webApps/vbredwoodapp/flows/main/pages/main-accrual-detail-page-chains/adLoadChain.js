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
      //    Each milestone's billing-confirmation is gated by where its DUE DATE
      //    falls relative to the accrual month (BRD §4.5):
      //      - due in a PRIOR month   → already billed: checked + locked
      //      - due in the CURRENT month → open: PM may confirm billing this month
      //      - due in a FUTURE month  → locked (cannot bill yet)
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
            var state;
            if (!ym)                                          state = 'future';
            else if (ym.y < py || (ym.y === py && ym.m < pmo)) state = 'past';
            else if (ym.y === py && ym.m === pmo)              state = 'current';
            else                                               state = 'future';
            var billed = m.is_billed === 'Y';
            // Past milestones are treated as already billed; current keeps stored
            // flag; future cannot be billed yet.
            var confirmed = state === 'past' ? true : (state === 'current' ? billed : false);
            return {
              milestone_id: m.milestone_id,
              name: m.milestone_name,
              due: m.due_date,
              amount: money(sym, m.amount),
              amount_num: Number(m.amount) || 0,
              billed: billed ? 'Yes' : 'No',
              confirm_state: state,
              status_label: state === 'past' ? 'Billed (prior month)' :
                            state === 'current' ? 'Due this month' : 'Upcoming',
              confirmArr: confirmed ? ['yes'] : [],
              // Billing confirmation date (when the milestone was/was is confirmed).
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

      // 5. Balance to Go (BTG) table — BRD layout: 5 rows × Total Hours / Cost / Revenue.
      //    Estimated figures use Corp Rate Master (cost/hr) and the Rate Card (bill rate/hr).
      //    Only the current month's ACTUAL figures are derivable from the data loaded on this
      //    page (the per-resource accrual lines). The remaining rows need the estimation's
      //    monthly schedule and the project's historical/forward timesheets, which are not
      //    loaded here — they are shown as "—" until that data is wired in.
      (function buildBtg() {
        const DASH = '—';
        function num(n) {
          if (n === null || n === undefined || n === '') return DASH;
          return Number(n).toLocaleString('en-US');
        }

        // Current month ACTUAL: hours from timesheet, revenue from rate-card bill rate.
        var curActualHrs = 0, curActualRev = 0, haveActual = false;
        lines.forEach(function (r) {
          if (r.total_ts_hours != null)     { curActualHrs += Number(r.total_ts_hours) || 0;     haveActual = true; }
          if (r.calculated_revenue != null) { curActualRev += Number(r.calculated_revenue) || 0; haveActual = true; }
        });

        $page.variables.btgRowsADP.data = [
          { label: 'Estimated till previous month', strong: false, hours: DASH, cost: DASH, revenue: DASH },
          { label: 'Actual till previous month',    strong: false, hours: DASH, cost: DASH, revenue: DASH },
          { label: 'Current Month-estimate',        strong: false, hours: DASH, cost: DASH, revenue: DASH },
          { label: 'Current Month-actual',          strong: false,
            hours:   haveActual ? num(curActualHrs) : DASH,
            cost:    DASH,
            revenue: haveActual ? money(sym, curActualRev) : DASH },
          { label: 'Balance estimate',              strong: true,  hours: DASH, cost: DASH, revenue: DASH }
        ];
      })();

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
