/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var MONTH_NAMES = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  function pad2(n) { return (n < 10 ? '0' : '') + n; }
  function num(v) { return (v == null || v === '') ? null : Number(v); }
  function parseYM(raw) { var s = String(raw).substring(0, 10).split('-'); return { year: parseInt(s[0], 10), month: parseInt(s[1], 10) }; }
  function buildMonths(startRaw, endRaw) {
    var result = [];
    if (!startRaw || !endRaw) return result;
    var s = parseYM(startRaw), e = parseYM(endRaw), cy = s.year, cm = s.month;
    while (cy < e.year || (cy === e.year && cm <= e.month)) {
      result.push({ key: cy + '-' + pad2(cm), label: MONTH_NAMES[cm] + ' ' + String(cy).slice(2) });
      cm++; if (cm > 12) { cm = 1; cy++; }
    }
    return result;
  }

  class loadVolumeChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;
      $page.variables.isFetching = true;

      try {
        /* Backfill header / dates if not passed as nav params */
        var startRaw = $page.variables.startDate, endRaw = $page.variables.endDate;
        var rcIdFromEst = null;
        try {
          var estResp = await Actions.callRest(context, { endpoint: 'oc_estimation/getEstimationById', uriParams: { id: estimationId } });
          if (estResp.ok) {
            var eb = estResp.body; if (typeof eb === 'string') { try { eb = JSON.parse(eb); } catch (e) { eb = {}; } }
            startRaw = startRaw || eb.startDate || eb.start_date || '';
            endRaw   = endRaw   || eb.endDate   || eb.end_date   || '';
            $page.variables.startDate = startRaw; $page.variables.endDate = endRaw;
            $page.variables.transEndDate   = $page.variables.transEndDate   || eb.transitionEndDate || eb.transition_end_date || '';
            $page.variables.clientName      = $page.variables.clientName      || eb.clientName      || eb.client_name      || '';
            $page.variables.opportunityName = $page.variables.opportunityName || eb.opportunityName || eb.opportunity_name || '';
            $page.variables.revenueModel    = $page.variables.revenueModel    || eb.model           || eb.revenue_model    || '';
            $page.variables.currencyCode    = $page.variables.currencyCode    || eb.currencyCode    || eb.currency_code    || 'INR';
            $page.variables.contractNumber  = $page.variables.contractNumber  || eb.contractNumber  || eb.contract_number  || '';
            $page.variables.projectNumber   = $page.variables.projectNumber   || eb.projectNumber   || eb.project_number   || '';
            rcIdFromEst = eb.rateCardId || eb.rate_card_id || null;
          }
        } catch (e) { /* continue with nav params */ }

        /* Build project months (used for page-level KPI / filter dropdown) */
        var months = buildMonths(startRaw, endRaw);
        var monthKeys = months.map(function (m) { return m.key; });
        var monthLabels = months.map(function (m) { return m.label; });

        /* Source line configs from the rate card linked to this estimation.
           Prefer the direct FK stored on the estimation (rcIdFromEst).
           Fall back to name-based matching for estimations created before
           migration 12 (where RATE_CARD_ID was NULL). */
        var cfgLines = [];
        try {
          var resolvedRcId = rcIdFromEst;

          if (!resolvedRcId) {
            // Legacy fallback: find rate card by client + opportunity name
            var listResp = await Actions.callRest(context, {
              endpoint: 'oc_ratecard/listRateCards', uriParams: {},
              parameters: { client_name: $page.variables.clientName }
            });
            if (listResp.ok) {
              var lb = listResp.body; if (typeof lb === 'string') { try { lb = JSON.parse(lb); } catch (e) { lb = {}; } }
              var allRc = Array.isArray(lb.items) ? lb.items : (Array.isArray(lb) ? lb : []);
              var clientL = ($page.variables.clientName || '').toLowerCase();
              var oppL    = ($page.variables.opportunityName || '').toLowerCase();
              var byOpp = oppL ? allRc.filter(function(rc) {
                return (rc.client_name || '').toLowerCase() === clientL &&
                       (rc.opportunity_name || '').toLowerCase() === oppL;
              }) : [];
              var matched = byOpp.length ? byOpp[0]
                : allRc.filter(function(rc) { return rc.status === 'Approved' && (rc.client_name || '').toLowerCase() === clientL; })[0]
                || allRc.filter(function(rc) { return rc.status === 'Approved'; })[0]
                || (allRc.length ? allRc[0] : null);
              if (matched) resolvedRcId = matched.rate_card_id;
            }
          }

          if (resolvedRcId) {
            var rcResp = await Actions.callRest(context, { endpoint: 'oc_ratecard/getRateCardById', uriParams: { id: resolvedRcId } });
            if (rcResp.ok) {
              var rb = rcResp.body; if (typeof rb === 'string') { try { rb = JSON.parse(rb); } catch (e) { rb = {}; } }
              cfgLines = (Array.isArray(rb.lines) ? rb.lines : []).filter(function (ln) { return ln.itemName; });
            }
          }
        } catch (e) { console.warn('[loadVolume] rate-card fetch failed:', e && (e.message || e)); }

        /* Read previously-saved volumes from DB (keyed by rate_card_line_id → monthKey → {v,m}) */
        var saved = {};
        var savedUniform = {};   /* rate_card_line_id → typed uniform volume (DB) */
        try {
          var monthResp = await Actions.callRest(context, {
            endpoint:  'oc_estimation/getAllVolMonthly',
            uriParams: { id: estimationId }
          });
          if (monthResp.ok) {
            var mb = monthResp.body;
            if (typeof mb === 'string') { try { mb = JSON.parse(mb); } catch (e2) { mb = {}; } }
            var dbRows = (mb && Array.isArray(mb.items)) ? mb.items : [];
            dbRows.forEach(function (row) {
              var rcId = row.rate_card_line_id;
              if (!rcId) return;
              if (!saved[rcId]) saved[rcId] = {};
              var mk = row.period_year + '-' + pad2(row.period_month);
              saved[rcId][mk] = { v: row.est_volume, r: row.est_revenue, m: false };
              /* line-level typed volume (migration 64) — same value on every row */
              if (row.monthly_estimated_volume != null) savedUniform[rcId] = Number(row.monthly_estimated_volume);
            });
          }
        } catch (e) { console.warn('[loadVolume] vol-monthly DB fetch failed:', e && (e.message || e)); }

        /* Read unsaved user inputs from sessionStorage — session wins over DB nulls */
        var sessData = {};
        try {
          var sessRaw = window.sessionStorage.getItem('volEst_' + estimationId);
          if (sessRaw) sessData = JSON.parse(sessRaw);
        } catch (e) { console.warn('[loadVolume] sessionStorage read failed:', e && (e.message || e)); }

        /* Build engine-ready line objects with a per-month estimate map */
        var volLines = cfgLines.map(function (ln, i) {
          var lineId = (ln.lineId != null) ? ln.lineId : (ln.lineNo != null ? ln.lineNo : (i + 1));

          /* Use the RC line's own effective dates; fall back to project dates */
          var lineMonths     = buildMonths(ln.effectiveStartDate || startRaw, ln.effectiveEndDate || endRaw);
          var lineMonthKeys   = lineMonths.map(function (m) { return m.key; });
          var lineMonthLabels = lineMonths.map(function (m) { return m.label; });

          var monthly = {};
          var savedLine = saved[lineId] || {};
          var sessLine  = sessData[lineId] || {};
          lineMonthKeys.forEach(function (mk) {
            var sv = savedLine[mk];
            var se = sessLine[mk];
            if (se && se.v != null) {
              monthly[mk] = { v: se.v, r: (se.r != null ? se.r : (sv ? sv.r : null)), m: false };
            } else {
              monthly[mk] = sv ? { v: sv.v, r: sv.r, m: !!sv.m } : { v: null, r: null, m: false };
            }
          });
          return {
            line_id: lineId,        // oc_rc_vol_line.LINE_ID — used as rateCardLineId in upsert
            line_no: ln.lineNo || (i + 1),
            item_id: ln.itemId || null,
            unit_id: ln.unitId || null,
            item_name: ln.itemName,
            unit_name: ln.unitName || '',
            rateType: ln.rateType || 'Flat',
            rate: num(ln.rate) || 0,
            fixedAmount: num(ln.fixedAmount) || 0,
            baseline: num(ln.baselineVolume) || 0,
            mbgApplicable: ln.mbgApplicable || 'No',
            mbg: num(ln.mbgAmount),
            deadbandApplicable: ln.deadbandApplicable || 'No',
            deadbandType: ln.deadbandType || null,
            upPct: num(ln.upsidePct) || 0,
            dnPct: num(ln.downsidePct) || 0,
            arcRate: num(ln.arcUnitRate) || 0,
            rrcRate: num(ln.rrcUnitRate) || 0,
            revenueCalcFrom: ln.revenueCalcFrom || null,
            slabs: (ln.slabs || []).map(function (s) { return { from: num(s.volumeFrom) || 0, to: (s.volumeTo == null ? null : Number(s.volumeTo)), rate: num(s.slabRate) || 0 }; }),
            tiers: (ln.tiers || []).map(function (t) { return { direction: t.direction, tierNo: num(t.tierNo), from: num(t.volumeFrom), to: (t.volumeTo == null ? null : Number(t.volumeTo)), unitRate: num(t.tierUnitRate) || 0, amount: num(t.tierAmount) || 0, pct: num(t.unitRateChangePct) }; }),
            months: lineMonthKeys,
            monthLabels: lineMonthLabels,
            monthly: monthly,
            uniformVolume: (function() {
              var fv = monthly[lineMonthKeys[0]] ? monthly[lineMonthKeys[0]].v : null;
              var allSame = fv != null && lineMonthKeys.every(function(mk) {
                var mv = monthly[mk];
                return mv && mv.v != null && Number(mv.v) === Number(fv);
              });
              if (allSame) return Number(fv);
              /* Months differ — keep showing the volume the user typed in the
                 list cell: unsaved intent (session) wins over the saved DB
                 value (migration 64). Null means "never typed" → the list
                 falls back to the per-month average. */
              if (sessLine.__uniform != null) return Number(sessLine.__uniform);
              if (savedUniform[lineId] != null) return savedUniform[lineId];
              return null;
            })()
          };
        });

        $page.variables.volLines = volLines;
        $page.variables.months = months;

        /* Month filter options for the detail view */
        $page.variables.monthFilterOptions.data = [{ value: '', label: 'All Months' }].concat(
          months.map(function (m) { return { value: m.key, label: m.label }; })
        );

        /* Build the list rows */
        $page.variables.listRowsADP.data = $page.functions.buildListRows(volLines, months);

        $page.variables.activeView = 'list';

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Load Error', message: (err && err.message) || 'Failed to load Volume Revenue Estimation.',
          type: 'error', displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadVolumeChain;
});
