/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var MONTH_NAMES = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  function pad2(n) { return (n < 10 ? '0' : '') + n; }
  function num(v) { return (v == null || v === '') ? null : Number(v); }
  function parseYM(raw) { var s = String(raw).substring(0, 10).split('-'); return { year: parseInt(s[0], 10), month: parseInt(s[1], 10) }; }

  /* Volume billing engine — chain copy (kept in sync with the page module). */
  function computeVolBilling(line, volume) {
    var rateType = line.rateType || 'Flat';
    var baseline = line.baseline || 0;
    var mbg = (line.mbgApplicable === 'Yes') ? (line.mbg != null ? line.mbg : null) : null;
    function applyMBG(rev) { return (mbg !== null && rev < mbg) ? mbg : rev; }
    function rnd(n) { return Math.round(n * 100) / 100; }
    var vol = (volume == null) ? 0 : Number(volume);
    if (isNaN(vol)) vol = 0;
    function tierAdj(vup, vlo) {
      var isArc = vol > vup;
      var adj = 0;
      if (line.deadbandType === 'Tier Range Based') {
        /* Find the single volume range that vol falls into; apply its flat amount */
        (line.tiers || []).forEach(function (t) {
          if (isArc && t.direction !== 'ARC') return;
          if (!isArc && t.direction !== 'RRC') return;
          var loOk = (t.from == null || vol >= t.from);
          var hiOk = (t.to == null || vol <= t.to);
          if (loOk && hiOk) { adj += isArc ? (t.amount || 0) : -(t.amount || 0); }
        });
        return adj;
      }
      /* Tier Based: offset-based accumulation from deadband boundary */
      var refArc = (line.revenueCalcFrom === 'Baseline') ? baseline : vup;
      var refRrc = (line.revenueCalcFrom === 'Baseline') ? baseline : vlo;
      var offset = isArc ? (vol - refArc) : (refRrc - vol);
      (line.tiers || []).forEach(function (t) {
        if (isArc && t.direction !== 'ARC') return;
        if (!isArc && t.direction !== 'RRC') return;
        var effTo = (t.to != null) ? t.to : offset;
        if (offset >= t.from) {
          var units = Math.min(offset, effTo) - t.from + 1;
          if (units > 0) { var tr = rnd(units * (t.unitRate || 0)); adj += isArc ? tr : -tr; }
        }
      });
      return adj;
    }
    if (rateType === 'Flat') {
      var rate = line.rate || 0;
      if ((line.deadbandApplicable || 'No') !== 'Yes') return applyMBG(rnd(vol * rate));
      var vup = baseline * (1 + (line.upPct || 0) / 100), vlo = baseline * (1 - (line.dnPct || 0) / 100);
      if (line.deadbandType === 'Flat') {
        var base = rnd(vol * rate);
        var adj = 0;
        if (vol > vup) adj = rnd((vol - vup) * (line.arcRate || 0));
        else if (vol < vlo) adj = -rnd((vlo - vol) * (line.rrcRate || 0));
        return applyMBG(rnd(base + adj));
      }
      if (line.deadbandType === 'Tier Range Based') {
        var base = rnd(baseline * rate);
        if (vol >= vlo && vol <= vup) return applyMBG(base);
        return applyMBG(rnd(base + tierAdj(vup, vlo)));
      }
      /* Tier Based */
      var base = rnd(vol * rate);
      if (vol >= vlo && vol <= vup) return applyMBG(base);
      return applyMBG(rnd(base + tierAdj(vup, vlo)));
    }
    if (rateType === 'Slab Incremental') {
      var t2 = 0;
      (line.slabs || []).forEach(function (s) { if (vol < s.from) return; var effTo = (s.to != null) ? s.to : vol; var u = Math.min(vol, effTo) - s.from + 1; if (u > 0) t2 += rnd(u * (s.rate || 0)); });
      return applyMBG(rnd(t2));
    }
    if (rateType === 'Slab Bulk') {
      var sr = 0;
      (line.slabs || []).forEach(function (s) { if (vol >= s.from && (s.to == null || vol <= s.to)) sr = s.rate || 0; });
      return applyMBG(rnd(vol * sr));
    }
    if (rateType === 'Fixed Amount') {
      var fixed = line.fixedAmount || 0;
      if ((line.deadbandApplicable || 'No') !== 'Yes') return applyMBG(rnd(fixed));
      var vupF = baseline * (1 + (line.upPct || 0) / 100), vloF = baseline * (1 - (line.dnPct || 0) / 100);
      if (line.deadbandType === 'Flat') {
        var adjF = 0;
        if (vol > vupF) adjF = rnd((vol - vupF) * (line.arcRate || 0));
        else if (vol < vloF) adjF = -rnd((vloF - vol) * (line.rrcRate || 0));
        return applyMBG(rnd(fixed + adjF));
      }
      if (vol >= vloF && vol <= vupF) return applyMBG(rnd(fixed));
      return applyMBG(rnd(fixed + tierAdj(vupF, vloF)));
    }
    return applyMBG(rnd(vol * (line.rate || 0)));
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

        /* Build project months */
        var months = [];
        if (startRaw && endRaw) {
          var s = parseYM(startRaw), e = parseYM(endRaw), cy = s.year, cm = s.month;
          while (cy < e.year || (cy === e.year && cm <= e.month)) {
            months.push({ key: cy + '-' + pad2(cm), label: MONTH_NAMES[cm] + ' ' + String(cy).slice(2) });
            cm++; if (cm > 12) { cm = 1; cy++; }
          }
        }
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
              saved[rcId][mk] = { v: row.est_volume, m: false };
            });
          }
        } catch (e) { console.warn('[loadVolume] vol-monthly DB fetch failed:', e && (e.message || e)); }

        /* Build engine-ready line objects with a per-month estimate map */
        var volLines = cfgLines.map(function (ln, i) {
          var lineId = (ln.lineId != null) ? ln.lineId : (ln.lineNo != null ? ln.lineNo : (i + 1));
          var monthly = {};
          var savedLine = saved[lineId] || {};
          monthKeys.forEach(function (mk) {
            var sv = savedLine[mk];
            monthly[mk] = sv ? { v: sv.v, m: !!sv.m } : { v: null, m: false };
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
            tiers: (ln.tiers || []).map(function (t) { return { direction: t.direction, from: num(t.volumeFrom) || 0, to: (t.volumeTo == null ? null : Number(t.volumeTo)), unitRate: num(t.tierUnitRate) || 0, amount: num(t.tierAmount) || 0 }; }),
            months: monthKeys,
            monthLabels: monthLabels,
            monthly: monthly
          };
        });

        $page.variables.volLines = volLines;
        $page.variables.months = months;

        /* Month filter options for the detail view */
        $page.variables.monthFilterOptions.data = [{ value: '', label: 'All Months' }].concat(
          months.map(function (m) { return { value: m.key, label: m.label }; })
        );

        /* Build the list rows */
        var mc = monthKeys.length;
        $page.variables.listRowsADP.data = volLines.map(function (line, i) {
          var firstKey = line.months[0];
          var ev = (firstKey && line.monthly[firstKey]) ? line.monthly[firstKey].v : null;
          var total = 0;
          line.months.forEach(function (mk) { var m = line.monthly[mk] || {}; total += (m.v == null) ? 0 : computeVolBilling(line, m.v); });
          return {
            line_id: line.line_id, line_idx: i,
            item_name: line.item_name || '—', unit_name: line.unit_name || '—',
            baseline_total: line.baseline || 0,
            est_volume: (ev == null ? null : Number(ev)),
            total_est_revenue: total
          };
        });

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
