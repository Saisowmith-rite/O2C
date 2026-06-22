/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var ORDS_BASE   = 'https://ords-sit.rite.digital/ords/o2c_uat';
  var STD_DAYS    = 21;   // C_STD_DAYS
  var STD_HRS_DAY = 8;    // C_STD_HRS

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

  /* Days in month that a resource line is active, expressed as fraction of the month */
  function prorateFactor(month, item) {
    var mS = new Date(month.year, month.month - 1, 1);
    var mE = new Date(month.year, month.month, 0);            // last day of month
    var iS = item.eff_start_date ? new Date(item.eff_start_date) : null;
    var iE = item.eff_end_date   ? new Date(item.eff_end_date)   : null;
    if (!iS || !iE) return 1;
    if (iE < mS || iS > mE) return 0;                        // not active this month
    var oS   = iS > mS ? iS : mS;
    var oE   = iE < mE ? iE : mE;
    var days = Math.round((oE - oS) / 86400000) + 1;
    return days / mE.getDate();
  }

  class loadTmBreakdownChain extends ActionChain {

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
        } catch(e) { console.warn('[tmBreakdown] header fetch failed:', e && e.message); }

        var startRaw     = est.startDate    || est.start_date    || $page.variables.startDate    || '';
        var endRaw       = est.endDate      || est.end_date      || $page.variables.endDate      || '';
        var transRaw     = est.transitionEndDate || est.transition_end_date || $page.variables.transEndDate || '';
        var currencyCode = est.currencyCode || est.currency_code || $page.variables.currencyCode || 'INR';

        $page.variables.currencyCode     = currencyCode;
        $page.variables.estimationNumber = est.estimationNumber || est.estimation_number || $page.variables.estimationNumber || '';
        $page.variables.estimationStatus = est.status           || $page.variables.estimationStatus || '';

        var months = buildProjectMonths(startRaw, endRaw);

        /* ── 2. Trigger save + load PNL rows ────────────────────────── */
        var laborRevTotal = 0, grossRevTotal = 0, totalCostTotal = 0,
            grossMarginTotal = 0, resourceCostTotal = 0;
        var pnlRows = [];

        try {
          await fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/save', {
            method: 'POST', credentials: 'include',
            headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
            body: JSON.stringify({ actor: 'VBCS', comments: '' })
          });
        } catch(e) { console.warn('[tmBreakdown] save non-fatal:', e && e.message); }

        try {
          var pnlResp = await fetch(
            ORDS_BASE + '/oc/estimations/' + estimationId + '/pnl',
            { credentials: 'include', headers: { 'Accept': 'application/json' } }
          );
          if (pnlResp.ok) {
            var pnlJson = await pnlResp.json();
            pnlRows = Array.isArray(pnlJson.items) ? pnlJson.items : [];
            pnlRows.forEach(function(r) {
              laborRevTotal    += num(r.labor_revenue);
              grossRevTotal    += num(r.gross_revenue);
              totalCostTotal   += num(r.total_cost);
              grossMarginTotal += num(r.gross_margin);
              resourceCostTotal += num(r.resource_cost);
            });
          }
        } catch(e) { console.warn('[tmBreakdown] pnl fetch failed:', e && e.message); }

        var labR  = rnd(laborRevTotal);
        var grR   = rnd(grossRevTotal);
        var tcR   = rnd(totalCostTotal);
        var gmR   = rnd(grossMarginTotal);
        var rcR   = rnd(resourceCostTotal);
        var gmpct = grR !== 0 ? rnd(gmR / grR * 100) : 0;

        $page.variables.summaryKpis = {
          laborRevenue:       labR,
          grossRevenue:       grR,
          totalCost:          tcR,
          grossMargin:        gmR,
          grossMarginPct:     gmpct,
          resourceCost:       rcR,
          laborRevFormula:    'Σ months: HC × Bill Rate/hr × 8 × 21 × Util%',
          grossRevFormula:    'Labor Revenue + Other Revenue',
          totalCostFormula:   'Resource cost + Direct costs + Overhead allocations',
          grossMarginFormula: '(' + fmt(grR) + ' − ' + fmt(tcR) + ') ÷ ' + fmt(grR) + ' × 100 = ' + gmpct.toFixed(2) + '%'
        };

        /* ── 2b. P&L Reconciliation table ────────────────────────────── */
        var PNL_DEFS = [
          { id: 'hdr_rev',   label: 'REVENUE',                     field: null,                     type: 'header'   },
          { id: 'labor_rev', label: 'Labor Revenue',                field: 'labor_revenue',          type: 'normal',  note: 'HC × Bill Rate/hr × 8 × 21 × Util% per resource (see Section 4)' },
          { id: 'other_rev', label: 'Other Revenue',                field: '_other_revenue',         type: 'normal',  note: 'OCR Revenue-type lines (see Section 2)' },
          { id: 'gross_rev', label: 'GROSS REVENUE',                field: 'gross_revenue',          type: 'total',   note: 'Labor + Other Revenue' },
          { id: 'discount',  label: 'Discount',                     field: 'discount',               type: 'normal'   },
          { id: 'net_rev',   label: 'NET REVENUE',                  field: 'net_revenue',            type: 'total'    },
          { id: 'hdr_dc',    label: 'DIRECT COSTS',                 field: null,                     type: 'header'   },
          { id: 'res_cost',  label: 'Resource Costs',               field: 'resource_cost',          type: 'normal',  note: 'Corp rate × billed hours per resource' },
          { id: 'od_lab',    label: 'Other Direct Labor',           field: 'other_direct_labor',     type: 'normal',  note: 'Other Cost & Revenue lines (Labor)' },
          { id: 'od_nlab',   label: 'Other Direct Non-Labor',       field: 'other_direct_non_labor', type: 'normal',  note: 'Other Cost & Revenue lines (Non-Labor)' },
          { id: 'travel',    label: 'Travel',                       field: 'travel_cost',            type: 'normal',  note: 'Travel % (GI) × Resource Cost' },
          { id: 'cont',      label: 'Contingency',                  field: 'contingency_cost',       type: 'normal',  note: 'Contingency % (GI) × Resource Cost' },
          { id: 'comm',      label: 'Commission',                   field: 'commission_cost',        type: 'normal',  note: 'Commissions % (GI) × Net Revenue' },
          { id: 'innov',     label: 'Innovation Fund',              field: 'innovation_cost',        type: 'normal',  note: 'Innovation Fund % (GI) × Resource Cost' },
          { id: 'tdc',       label: 'TOTAL DIRECT COSTS',           field: 'total_direct_cost',      type: 'subtotal' },
          { id: 'dgm',       label: 'DIRECT GROSS MARGIN',          field: 'direct_gm',              type: 'subtotal' },
          { id: 'mgmt',      label: 'Mgmt Overhead',                field: 'mgmt_overhead',          type: 'normal',  note: 'Mgmt Overheads % (GI) × Net Revenue' },
          { id: 'gm',        label: 'GROSS MARGIN',                 field: 'gross_margin',           type: 'total'    },
          { id: 'hdr_sga',   label: 'SGA & TOTAL',                  field: null,                     type: 'header'   },
          { id: 'sga',       label: 'SGA Costs',                    field: 'sga_cost',               type: 'normal',  note: 'SGA % (GI) × Net Revenue' },
          { id: 'tc',        label: 'TOTAL COSTS',                  field: 'total_cost',             type: 'total'    },
          { id: 'om',        label: 'OPERATING MARGIN',             field: 'operating_margin',       type: 'total'    }
        ];

        var pnlByMk = {};
        pnlRows.forEach(function(r) {
          r._other_revenue = rnd(num(r.gross_revenue) - num(r.labor_revenue) - num(r.volume_revenue));
          pnlByMk[r.period_year + '-' + pad2(r.period_month)] = r;
        });

        var pnlCols = [
          { headerText: 'P&L Line Item', field: 'row_label', width: '230px', frozenEdge: 'start' },
          { headerText: 'Source',        field: 'row_note',  width: '260px' }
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

        /* ── 3. Resource Loading (same as Volume Billing breakdown) ─── */
        try {
          var rlsResp = await Actions.callRest(context, {
            endpoint: 'oc_estimation/getRlsLines', uriParams: { id: estimationId }
          });
          if (rlsResp.ok) {
            var rlsBody  = rlsResp.body || {};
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
              { headerText: 'Type',         field: 'res_type',  width: '110px' },
              { headerText: 'Alloc %',      field: 'alloc_pct', width: '80px'  },
              { headerText: 'Corp Rate/hr', field: 'corp_rate', width: '110px' },
              { headerText: 'Bill Rate/hr', field: 'bill_rate', width: '110px' }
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
                alloc_pct: (item.allocation_pct != null ? item.allocation_pct : 100) + '%',
                corp_rate: num(item.corp_rate_per_hr).toFixed(2),
                bill_rate: num(item.bill_rate_per_hr).toFixed(2)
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
              return row;
            });

            $page.variables.rlsTableColumns = rlsCols;
            $page.variables.rlsTableADP.data = rlsRows;
          }
        } catch(e) { console.warn('[tmBreakdown] RLS fetch failed:', e && e.message); }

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
        } catch(e) { console.warn('[tmBreakdown] OCR fetch failed:', e && e.message); }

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
        } catch(e) { console.warn('[tmBreakdown] GI fetch failed:', e && e.message); }

        /* ── 6. T&M Labor Billing Breakdown ─────────────────────────── */
        /*  Re-read RLS from existing store (already fetched above)       */
        try {
          var tmResp = await Actions.callRest(context, {
            endpoint: 'oc_estimation/getRlsLines', uriParams: { id: estimationId }
          });
          if (tmResp.ok) {
            var tmBody  = tmResp.body || {};
            var tmItems = Array.isArray(tmBody.items) ? tmBody.items
                        : (Array.isArray(tmBody) ? tmBody : []);

            /* Build a lookup: rc_labor_line_id → uom_bill_rate from rate card lines */
            /* We fetch the rate card once using the estimation's rate_card_id         */
            var uomRateMap = {};
            try {
              var rcResp2 = await Actions.callRest(context, {
                endpoint: 'oc_estimation/getEstimationById', uriParams: { id: estimationId }
              });
              var rcId = null;
              if (rcResp2.ok) {
                var rcB = rcResp2.body || {};
                if (typeof rcB === 'string') { try { rcB = JSON.parse(rcB); } catch(e3) { rcB = {}; } }
                rcId = rcB.rateCardId || rcB.rate_card_id || null;
              }
              if (rcId) {
                var rcDetailResp = await Actions.callRest(context, {
                  endpoint: 'oc_ratecard/getRateCardById', uriParams: { id: rcId }
                });
                if (rcDetailResp.ok) {
                  var rcDetail = rcDetailResp.body || {};
                  if (typeof rcDetail === 'string') { try { rcDetail = JSON.parse(rcDetail); } catch(e4) { rcDetail = {}; } }
                  (Array.isArray(rcDetail.lines) ? rcDetail.lines : []).forEach(function(ln) {
                    var lid = ln.lineId != null ? ln.lineId : ln.line_id;
                    if (lid != null) uomRateMap[lid] = num(ln.uomBillRate || ln.uom_bill_rate || ln.uomUnitRate || 0);
                  });
                }
              }
            } catch(e5) { console.warn('[tmBreakdown] rate card lookup failed:', e5 && e5.message); }

            /* Fixed columns — Option B: monthly flat amount, no hours columns */
            var tmCols = [
              { headerText: 'Role',              field: 'role_name',    width: '170px', frozenEdge: 'start' },
              { headerText: 'Grade',             field: 'grade',        width: '80px'  },
              { headerText: 'Country',           field: 'country',      width: '110px' },
              { headerText: 'Month',             field: 'month_lbl',    width: '75px'  },
              { headerText: 'HC (prorated)',     field: 'hc_pro',       width: '100px' },
              { headerText: 'UOM Bill Rate/mo',  field: 'uom_rate',     width: '130px' },
              { headerText: 'Util %',            field: 'util_pct',     width: '70px'  },
              { headerText: 'Formula',           field: 'formula',      width: '280px' },
              { headerText: 'Labor Revenue',     field: 'labor_rev',    width: '115px' },
              { headerText: 'Corp Rate/hr',      field: 'corp_rate',    width: '105px' },
              { headerText: 'Resource Cost',     field: 'res_cost',     width: '115px' }
            ];

            var tmRows      = [];
            var grandLabRev  = 0;
            var grandResCost = 0;

            tmItems.forEach(function(item) {
              var rc       = num(item.resource_count) || 1;
              var alloc    = num(item.allocation_pct) || 100;
              var corpRate = num(item.corp_rate_per_hr);
              var utilPct  = num(item.utilization_pct) != null ? num(item.utilization_pct) : 100;
              /* uom_bill_rate: live from rate card map; fallback to stored bill_rate_per_hr × 168 */
              var rcLineId   = item.rc_labor_line_id != null ? item.rc_labor_line_id : null;
              var uomBillRate = rcLineId != null && uomRateMap[rcLineId] != null
                ? uomRateMap[rcLineId]
                : num(item.bill_rate_per_hr) * STD_HRS_DAY * STD_DAYS;

              var roleLabRev  = 0;
              var roleResCost = 0;

              months.forEach(function(m) {
                var pro = prorateFactor(m, item);
                if (pro <= 0) return;

                var hcPro   = rnd(rc * (alloc / 100) * pro);
                /* Labor Revenue = HC × uom_bill_rate × util% */
                var labRev  = rnd(hcPro * uomBillRate * (utilPct / 100));
                /* Resource Cost = HC × corp_rate × 8hrs × 21days × util% */
                var resCost = rnd(hcPro * corpRate * STD_HRS_DAY * STD_DAYS * (utilPct / 100));

                var formulaStr = fmt(hcPro)
                  + ' × ' + fmt(uomBillRate) + '/mo'
                  + ' × ' + utilPct + '% = ' + fmt(labRev);

                tmRows.push({
                  tm_key:    item.line_no + '_' + m.key,
                  role_name: item.role_name || ('Line ' + item.line_no),
                  grade:     item.grade     || '—',
                  country:   item.country_name || '—',
                  month_lbl: m.label,
                  hc_pro:    hcPro,
                  uom_rate:  fmt(uomBillRate),
                  util_pct:  utilPct + '%',
                  formula:   formulaStr,
                  labor_rev: labRev,
                  corp_rate: corpRate.toFixed(2),
                  res_cost:  resCost
                });

                roleLabRev  += labRev;
                roleResCost += resCost;
              });

              /* Per-role subtotal row */
              if (months.length > 0) {
                grandLabRev  += rnd(roleLabRev);
                grandResCost += rnd(roleResCost);
                tmRows.push({
                  tm_key:    item.line_no + '_SUBTOTAL',
                  role_name: (item.role_name || 'Line ' + item.line_no) + ' — SUBTOTAL',
                  grade:     '', country:   '',
                  month_lbl: months.length + ' months',
                  hc_pro:    '', uom_rate: '', util_pct: '',
                  formula:   '∑ ' + months.length + ' months',
                  labor_rev: rnd(roleLabRev),
                  corp_rate: '',
                  res_cost:  rnd(roleResCost)
                });
              }
            });

            /* Grand total row */
            tmRows.push({
              tm_key:    'TM_GRAND_TOTAL',
              role_name: '= LABOR REVENUE TOTAL',
              grade:     '', country: '', month_lbl: '',
              hc_pro:    '', uom_rate: '', util_pct: '',
              formula:   '∑ all roles',
              labor_rev: rnd(grandLabRev),
              corp_rate: '',
              res_cost:  rnd(grandResCost)
            });

            $page.variables.tmTableColumns = tmCols;
            $page.variables.tmTableADP.data = tmRows;
          }
        } catch(e) { console.warn('[tmBreakdown] T&M billing detail failed:', e && e.message); }

      } catch(err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Load Error',
          message: (err && err.message) || 'Failed to load T&M Calculation Breakdown.',
          type: 'error', displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadTmBreakdownChain;
});
