/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';

  var MONTH_NAMES = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
                         'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  function pad2(n)  { return (n < 10 ? '0' : '') + n; }
  function rnd(n)   { return Math.round(n * 100) / 100; }
  function num(v)   { return (v == null || v === '') ? 0 : Number(v) || 0; }
  function fmt(n)   {
    var x = Number(n);
    return isNaN(x) ? String(n) : x.toLocaleString('en-IN', { maximumFractionDigits: 2, minimumFractionDigits: 0 });
  }

  function parseDate(raw) {
    if (!raw) return null;
    var s = String(raw).substring(0, 10).split('-');
    if (s.length === 3) return { year: parseInt(s[0], 10), month: parseInt(s[1], 10) };
    return null;
  }

  function buildProjectMonths(startRaw, endRaw) {
    var s = parseDate(startRaw), e = parseDate(endRaw);
    if (!s || !e) return [];
    var months = [], cy = s.year, cm = s.month;
    while (cy < e.year || (cy === e.year && cm <= e.month)) {
      months.push({ key: cy + '-' + pad2(cm), label: MONTH_NAMES[cm] + ' ' + String(cy).slice(2), year: cy, month: cm });
      cm++; if (cm > 12) { cm = 1; cy++; }
    }
    return months;
  }

  class loadCapacityBreakdownChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;
      $page.variables.isFetching = true;

      try {
        /* ── 1. Estimation header ──────────────────────────────────── */
        var est = {};
        try {
          var estResp = await Actions.callRest(context, {
            endpoint: 'oc_estimation/getEstimationById',
            uriParams: { id: estimationId }
          });
          if (estResp.ok) {
            var rb = estResp.body;
            if (typeof rb === 'string') { try { rb = JSON.parse(rb); } catch(e) { rb = {}; } }
            est = rb || {};
          }
        } catch(e) { console.warn('[capacityBreakdown] header fetch failed:', e && e.message); }

        var startRaw     = est.startDate    || est.start_date    || $page.variables.startDate    || '';
        var endRaw       = est.endDate      || est.end_date      || $page.variables.endDate      || '';
        var transRaw     = est.transitionEndDate || est.transition_end_date || $page.variables.transEndDate || '';
        var currencyCode = est.currencyCode || est.currency_code || $page.variables.currencyCode || 'INR';
        var rcId         = est.rateCardId   || est.rate_card_id  || null;

        $page.variables.currencyCode     = currencyCode;
        $page.variables.estimationNumber = est.estimationNumber || est.estimation_number || $page.variables.estimationNumber || '';
        $page.variables.estimationStatus = est.status           || $page.variables.estimationStatus || '';

        var months = buildProjectMonths(startRaw, endRaw);

        /* ── 2. Trigger save + load PNL rows ────────────────────────── */
        var fixedRevTotal = 0, laborRevTotal = 0, grossRevTotal = 0,
            totalCostTotal = 0, grossMarginTotal = 0, resourceCostTotal = 0;
        var pnlRows = [];

        try {
          await fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/save', {
            method: 'POST', credentials: 'include',
            headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
            body: JSON.stringify({ actor: 'VBCS', comments: '' })
          });
        } catch(e) { console.warn('[capacityBreakdown] save non-fatal:', e && e.message); }

        try {
          var pnlResp = await fetch(
            ORDS_BASE + '/oc/estimations/' + estimationId + '/pnl',
            { credentials: 'include', headers: { 'Accept': 'application/json' } }
          );
          if (pnlResp.ok) {
            var pnlJson = await pnlResp.json();
            pnlRows = Array.isArray(pnlJson.items) ? pnlJson.items : [];
            pnlRows.forEach(function(r) {
              fixedRevTotal    += num(r.fixed_revenue);
              laborRevTotal    += num(r.labor_revenue);
              grossRevTotal    += num(r.gross_revenue);
              totalCostTotal   += num(r.total_cost);
              grossMarginTotal += num(r.gross_margin);
              resourceCostTotal += num(r.resource_cost);
            });
          }
        } catch(e) { console.warn('[capacityBreakdown] pnl fetch failed:', e && e.message); }

        var fixR  = rnd(fixedRevTotal);
        var labR  = rnd(laborRevTotal);
        var grR   = rnd(grossRevTotal);
        var tcR   = rnd(totalCostTotal);
        var gmR   = rnd(grossMarginTotal);
        var rcR   = rnd(resourceCostTotal);
        var gmpct = grR !== 0 ? rnd(gmR / grR * 100) : 0;

        $page.variables.summaryKpis = {
          fixedRevenue:       fixR,
          laborRevenue:       labR,
          grossRevenue:       grR,
          totalCost:          tcR,
          grossMargin:        gmR,
          grossMarginPct:     gmpct,
          resourceCost:       rcR,
          fixedRevFormula:    'Total RC Milestones ÷ ' + months.length + ' contract months',
          grossRevFormula:    'Fixed + Labor + Other Revenue',
          totalCostFormula:   'Resource cost + Direct costs + Overhead allocations',
          grossMarginFormula: '(' + fmt(grR) + ' − ' + fmt(tcR) + ') ÷ ' + fmt(grR) + ' × 100 = ' + gmpct.toFixed(2) + '%'
        };

        /* ── 2b. P&L Reconciliation table ────────────────────────────── */
        var PNL_DEFS = [
          { id: 'hdr_rev',    label: 'REVENUE',                        field: null,                     type: 'header'   },
          { id: 'fixed_rev',  label: 'Fixed Revenue (Milestones)',      field: 'fixed_revenue',          type: 'normal',  note: 'RC Milestone total ÷ contract months (see Section 4)' },
          { id: 'labor_rev',  label: 'Labor Revenue',                   field: 'labor_revenue',          type: 'normal',  note: 'HC × Corp Rate/hr × 8 × 21 × Util% per resource (see Section 1)' },
          { id: 'other_rev',  label: 'Other Revenue',                   field: '_other_revenue',         type: 'normal',  note: 'OCR Revenue-type lines (see Section 2)' },
          { id: 'gross_rev',  label: 'GROSS REVENUE',                   field: 'gross_revenue',          type: 'total',   note: 'Fixed + Labor + Other Revenue' },
          { id: 'discount',   label: 'Discount',                        field: 'discount',               type: 'normal'   },
          { id: 'net_rev',    label: 'NET REVENUE',                     field: 'net_revenue',            type: 'total'    },
          { id: 'hdr_dc',     label: 'DIRECT COSTS',                    field: null,                     type: 'header'   },
          { id: 'res_cost',   label: 'Resource Costs',                  field: 'resource_cost',          type: 'normal',  note: 'Corp rate × headcount × 8 hrs × 21 days × Util%' },
          { id: 'od_lab',     label: 'Other Direct Labor',              field: 'other_direct_labor',     type: 'normal',  note: 'Other Cost & Revenue lines (Labor)' },
          { id: 'od_nlab',    label: 'Other Direct Non-Labor',          field: 'other_direct_non_labor', type: 'normal',  note: 'Other Cost & Revenue lines (Non-Labor)' },
          { id: 'travel',     label: 'Travel',                          field: 'travel_cost',            type: 'normal',  note: 'Travel % (GI) × Resource Cost' },
          { id: 'cont',       label: 'Contingency',                     field: 'contingency_cost',       type: 'normal',  note: 'Contingency % (GI) × Resource Cost' },
          { id: 'comm',       label: 'Commission',                      field: 'commission_cost',        type: 'normal',  note: 'Commissions % (GI) × Net Revenue' },
          { id: 'innov',      label: 'Innovation Fund',                 field: 'innovation_cost',        type: 'normal',  note: 'Innovation Fund % (GI) × Resource Cost' },
          { id: 'tdc',        label: 'TOTAL DIRECT COSTS',              field: 'total_direct_cost',      type: 'subtotal' },
          { id: 'dgm',        label: 'DIRECT GROSS MARGIN',             field: 'direct_gm',              type: 'subtotal' },
          { id: 'mgmt',       label: 'Mgmt Overhead',                   field: 'mgmt_overhead',          type: 'normal',  note: 'Mgmt Overheads % (GI) × Net Revenue' },
          { id: 'gm',         label: 'GROSS MARGIN',                    field: 'gross_margin',           type: 'total'    },
          { id: 'hdr_sga',    label: 'SGA & TOTAL',                     field: null,                     type: 'header'   },
          { id: 'sga',        label: 'SGA Costs',                       field: 'sga_cost',               type: 'normal',  note: 'SGA % (GI) × Net Revenue' },
          { id: 'tc',         label: 'TOTAL COSTS',                     field: 'total_cost',             type: 'total'    },
          { id: 'om',         label: 'OPERATING MARGIN',                field: 'operating_margin',       type: 'total'    }
        ];

        var pnlByMk = {};
        pnlRows.forEach(function(r) {
          /* other_revenue = gross_revenue minus fixed and labor components */
          r._other_revenue = rnd(num(r.gross_revenue) - num(r.fixed_revenue) - num(r.labor_revenue));
          pnlByMk[r.period_year + '-' + pad2(r.period_month)] = r;
        });

        var pnlCols = [
          { headerText: 'P&L Line Item', field: 'row_label', width: '250px', frozenEdge: 'start' },
          { headerText: 'Source',        field: 'row_note',  width: '300px' }
        ];
        months.forEach(function(m) {
          pnlCols.push({ headerText: m.label, field: 'mk_' + m.key.replace('-', '_'), width: '110px' });
        });
        pnlCols.push({ headerText: 'TOTAL', field: 'pnl_total', width: '130px' });

        var pnlTableRows = PNL_DEFS.map(function(def) {
          var lbl = def.type === 'header'   ? '── ' + def.label + ' ──'
                  : def.type === 'total'    ? '= '  + def.label
                  : def.type === 'subtotal' ? '= '  + def.label
                  : '    ' + def.label;
          var row = { row_id: def.id, row_label: lbl, row_note: def.note || '' };
          if (!def.field) {
            months.forEach(function(m) { row['mk_' + m.key.replace('-', '_')] = ''; });
            row.pnl_total = '';
          } else {
            var total = 0;
            months.forEach(function(m) {
              var r   = pnlByMk[m.key];
              var val = r ? rnd(num(r[def.field])) : 0;
              row['mk_' + m.key.replace('-', '_')] = val;
              total += val;
            });
            row.pnl_total = rnd(total);
          }
          return row;
        });

        $page.variables.pnlTableColumns = pnlCols;
        $page.variables.pnlTableADP.data = pnlTableRows;

        /* ── 3. Resource Loading ─────────────────────────────────────── */
        try {
          /* Cache-busted native fetch — see note on the RLS page: Actions.callRest can
             serve a stale cached list, dropping just-added resources. ?nocache= = fresh. */
          var rlsResp = await fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/rls?nocache=' + Date.now(),
            { credentials: 'include', headers: { 'Accept': 'application/json' } });
          if (rlsResp.ok) {
            var rlsBody  = await rlsResp.json();
            var rlsItems = Array.isArray(rlsBody.items) ? rlsBody.items
                         : (Array.isArray(rlsBody) ? rlsBody : []);

            var rlsMinStart = null, rlsMaxEnd = null;
            rlsItems.forEach(function(item) {
              if (item.eff_start_date) { var d  = new Date(item.eff_start_date); if (!rlsMinStart || d  < rlsMinStart) rlsMinStart = d;  }
              if (item.eff_end_date)   { var d2 = new Date(item.eff_end_date);   if (!rlsMaxEnd   || d2 > rlsMaxEnd)   rlsMaxEnd   = d2; }
            });

            var rlsMonthCols = [];
            if (rlsMinStart && rlsMaxEnd) {
              var cy = rlsMinStart.getFullYear(), cm = rlsMinStart.getMonth() + 1;
              var ey = rlsMaxEnd.getFullYear(),   em = rlsMaxEnd.getMonth() + 1;
              while (cy < ey || (cy === ey && cm <= em)) {
                var lbl2 = MONTH_NAMES[cm] + ' ' + String(cy).slice(2);
                rlsMonthCols.push({ label: lbl2, field: 'hc_' + cy + '_' + pad2(cm), year: cy, month: cm });
                cm++; if (cm > 12) { cm = 1; cy++; }
              }
            }

            var rlsCols = [
              { headerText: 'Role',         field: 'role_name', width: '180px', frozenEdge: 'start' },
              { headerText: 'Grade',        field: 'grade',     width: '80px'  },
              { headerText: 'Country',      field: 'country',   width: '110px' },
              { headerText: 'Type',            field: 'res_type',       width: '110px' },
              { headerText: 'Billable Status', field: 'billing_status', width: '110px' },
              { headerText: 'Alloc %',         field: 'alloc_pct',      width: '80px'  },
              { headerText: 'Corp Rate/hr',    field: 'corp_rate',      width: '110px' }
            ];
            rlsMonthCols.forEach(function(m) {
              rlsCols.push({ headerText: m.label, field: m.field, width: '80px' });
            });

            var rlsRows = rlsItems.map(function(item) {
              var iStart = item.eff_start_date ? new Date(item.eff_start_date) : null;
              var iEnd   = item.eff_end_date   ? new Date(item.eff_end_date)   : null;
              var rc    = item.resource_count  || 1;
              var alloc = (item.allocation_pct || 100) / 100;
              var row = {
                role_name: item.role_name || ('Line ' + item.line_no),
                grade:     item.grade     || '—',
                country:   item.country_name || '—',
                res_type:  item.resource_type || '—',
                billing_status: item.billing_status || '—',
                alloc_pct: (item.allocation_pct != null ? item.allocation_pct : 100) + '%',
                corp_rate: num(item.corp_rate_per_hr).toFixed(2)
              };
              rlsMonthCols.forEach(function(m) {
                if (!iStart || !iEnd) { row[m.field] = ''; return; }
                var mS = new Date(m.year, m.month - 1, 1);
                var mE = new Date(m.year, m.month, 0);
                if (iEnd < mS || iStart > mE) { row[m.field] = ''; return; }
                var oS   = iStart > mS ? iStart : mS;
                var oE   = iEnd   < mE ? iEnd   : mE;
                var days = Math.round((oE - oS) / 86400000) + 1;
                var hc   = Math.round((days / mE.getDate()) * rc * alloc * 100) / 100;
                row[m.field] = hc > 0 ? hc : '';
              });
              /* Key each row by its ENTIRE content so same-role resources that differ in
                 any column (billing status, dates, rates, monthly HC) are NOT collapsed
                 by the ADP; only truly identical rows dedup. */
              row.rowKey = JSON.stringify(row);
              return row;
            });

            $page.variables.rlsTableColumns = rlsCols;
            $page.variables.rlsTableADP.data = rlsRows;
          }
        } catch(e) { console.warn('[capacityBreakdown] RLS fetch failed:', e && e.message); }

        /* ── 4. Other Cost & Revenue ─────────────────────────────────── */
        try {
          var ocrResp = await Actions.callRest(context, {
            endpoint: 'oc_estimation/getOtherCosts', uriParams: { id: estimationId }
          });
          if (ocrResp.ok) {
            var ocrBody  = ocrResp.body || {};
            if (typeof ocrBody === 'string') { try { ocrBody = JSON.parse(ocrBody); } catch(e2) { ocrBody = {}; } }
            var ocrItems = Array.isArray(ocrBody.items) ? ocrBody.items
                         : (Array.isArray(ocrBody) ? ocrBody : []);

            var ocrCols = [
              { headerText: 'Category',    field: 'category',    width: '110px', frozenEdge: 'start' },
              { headerText: 'Type',        field: 'cost_type',   width: '140px' },
              { headerText: 'Vendor',      field: 'vendor_name', width: '140px' },
              { headerText: 'Description', field: 'description', width: '200px' }
            ];
            months.forEach(function(m) {
              ocrCols.push({ headerText: m.label, field: 'amt_' + m.key.replace('-', '_'), width: '110px' });
            });

            var ocrRows = ocrItems.map(function(item) {
              var row = {
                category:    item.category    || '—',
                cost_type:   item.cost_type   || item.cost_type_name || '—',
                vendor_name: item.vendor_name || '—',
                description: item.description || '—'
              };
              months.forEach(function(m) {
                var mk   = m.year + '-' + pad2(m.month);
                var amts = item.monthly_amounts || {};
                var amt  = amts[mk] != null ? amts[mk] : (amts[m.key] != null ? amts[m.key] : null);
                row['amt_' + m.key.replace('-', '_')] = amt != null ? rnd(amt) : '—';
              });
              return row;
            });

            $page.variables.ocrTableColumns = ocrCols;
            $page.variables.ocrTableADP.data = ocrRows;
          }
        } catch(e) { console.warn('[capacityBreakdown] OCR fetch failed:', e && e.message); }

        /* ── 5. General Inputs (by year) ─────────────────────────────── */
        try {
          var start  = parseDate(startRaw);
          var end2   = parseDate(endRaw);
          var trans  = transRaw ? parseDate(transRaw) : null;
          var totalMonths = start && end2
            ? (end2.year - start.year) * 12 + (end2.month - start.month) : 0;
          var transMonths = (trans && start && trans.year >= start.year)
            ? (trans.year - start.year) * 12 + (trans.month - start.month) : 0;
          var normalMonths = totalMonths - transMonths;
          $page.variables.gi_hasYear0  = transMonths > 0;
          $page.variables.gi_yearCount = Math.min(5, Math.max(1, Math.ceil(Math.max(1, normalMonths) / 12)));

          var giResp = await Actions.callRest(context, {
            endpoint: 'oc_estimation/getGeneralInputs', uriParams: { id: estimationId }
          });
          if (giResp.ok) {
            var giBody = giResp.body || {};
            var giRows = Array.isArray(giBody.items) ? giBody.items
                       : (Array.isArray(giBody) ? giBody : []);
            giRows.sort(function(a, b) { return (a.year_index || 0) - (b.year_index || 0); });

            if (giRows.length > 0) {
              var COL_MAP = {
                travel: 'travel_pct', contingency: 'contingency_pct',
                commissions: 'commissions_pct', innovFund: 'innovation_fund_pct',
                mgmtOverheads: 'mgmt_overheads_pct', sgaCosts: 'sga_costs_pct',
                annualRateDiscount: 'annual_rate_discount_pct',
                contractorCOLA: 'contractor_cola_pct'
              };
              var gi_vals = {};
              Object.keys(COL_MAP).forEach(function(f) {
                gi_vals[f] = giRows.map(function(r) { return Number(r[COL_MAP[f]]) || 0; })
                                   .concat([0, 0, 0, 0, 0, 0]).slice(0, 6);
              });
              $page.variables.gi_values = gi_vals;
            }
          }
        } catch(e) { console.warn('[capacityBreakdown] GI fetch failed:', e && e.message); }

        /* ── 6. Fixed Revenue — Milestone Schedule ───────────────────── */
        try {
          if (!rcId) {
            $page.variables.milestoneSummary = {
              totalAmount: 0, contractMonths: months.length, monthlyFixedRev: 0
            };
            $page.variables.milestoneTableColumns = [
              { headerText: '#',               field: 'line_no',          width: '60px'  },
              { headerText: 'Milestone Name',  field: 'milestone_name',   width: '220px' },
              { headerText: 'Target Date',     field: 'target_date',      width: '120px' },
              { headerText: 'Fixed Amount',    field: 'fixed_amount',     width: '140px' },
              { headerText: '% of Total',      field: 'pct_of_total',     width: '100px' },
              { headerText: 'Accrual Status',  field: 'accrual_status',   width: '130px' }
            ];
            $page.variables.milestoneTableADP.data = [];
          } else {
            var msResp = await fetch(
              ORDS_BASE + '/oc/milestone/' + rcId + '/milestones',
              { credentials: 'include', headers: { 'Accept': 'application/json' } }
            );
            var milestones = [];
            if (msResp.ok) {
              var msJson = await msResp.json();
              milestones = Array.isArray(msJson.items) ? msJson.items : [];
            }

            /* Filter out cancelled milestones for the revenue calculation */
            var activeMilestones = milestones.filter(function(m) {
              return (m.accrual_status || '').toLowerCase() !== 'cancelled';
            });

            var totalAmount = rnd(activeMilestones.reduce(function(sum, m) {
              return sum + num(m.fixed_amount);
            }, 0));

            var contractMonths = months.length || 1;
            var monthlyFixedRev = rnd(totalAmount / contractMonths);

            $page.variables.milestoneSummary = {
              totalAmount:     totalAmount,
              contractMonths:  contractMonths,
              monthlyFixedRev: monthlyFixedRev
            };

            var msCols = [
              { headerText: '#',               field: 'line_no',          width: '60px',  frozenEdge: 'start' },
              { headerText: 'Milestone Name',  field: 'milestone_name',   width: '220px' },
              { headerText: 'Target Date',     field: 'target_date',      width: '120px' },
              { headerText: 'Fixed Amount',    field: 'fixed_amount_fmt', width: '140px' },
              { headerText: '% of Total',      field: 'pct_of_total',     width: '100px' },
              { headerText: 'Accrual Status',  field: 'accrual_status',   width: '130px' },
              { headerText: 'Sign-off',        field: 'sign_off_def',     width: '200px' }
            ];

            var msRows = milestones.map(function(m) {
              var amt       = num(m.fixed_amount);
              var pctOfTot  = totalAmount > 0 ? rnd(amt / totalAmount * 100) : 0;
              return {
                line_no:          m.line_no || '—',
                milestone_name:   m.milestone_name  || '—',
                target_date:      m.target_date      || '—',
                fixed_amount_fmt: amt.toLocaleString('en-IN', { maximumFractionDigits: 2, minimumFractionDigits: 0 }),
                pct_of_total:     pctOfTot.toFixed(1) + '%',
                accrual_status:   m.accrual_status   || 'Active',
                sign_off_def:     m.sign_off_definition || '—',
                milestone_id:     m.milestone_id || m.line_no
              };
            });

            /* Grand total row */
            if (msRows.length > 0) {
              msRows.push({
                milestone_id:     'MS_TOTAL',
                line_no:          '',
                milestone_name:   '= TOTAL MILESTONE VALUE',
                target_date:      '',
                fixed_amount_fmt: totalAmount.toLocaleString('en-IN', { maximumFractionDigits: 2, minimumFractionDigits: 0 }),
                pct_of_total:     '100%',
                accrual_status:   '',
                sign_off_def:     ''
              });
            }

            $page.variables.milestoneTableColumns = msCols;
            $page.variables.milestoneTableADP.data = msRows;
          }
        } catch(e) { console.warn('[capacityBreakdown] milestones fetch failed:', e && e.message); }

      } catch(err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Load Error',
          message: (err && err.message) || 'Failed to load Capacity Calculation Breakdown.',
          type: 'error', displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadCapacityBreakdownChain;
});
