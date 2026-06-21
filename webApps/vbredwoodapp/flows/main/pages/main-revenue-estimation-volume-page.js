/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainRevenueEstimationVolumePage {

    formatCurrency(amount, currencyCode) {
      if (amount == null || amount === '') return '—';
      const code = currencyCode || 'INR';
      try {
        return new Intl.NumberFormat(code === 'USD' ? 'en-US' : 'en-IN', {
          style: 'currency', currency: code, minimumFractionDigits: 0, maximumFractionDigits: 0
        }).format(amount);
      } catch (e) {
        return Number(amount).toLocaleString('en-IN', { minimumFractionDigits: 0 }) + ' ' + code;
      }
    }

    /* Plain integer formatting; null/blank -> em dash */
    fmtNum(n) {
      if (n == null || n === '') return '—';
      return Number(n).toLocaleString('en-IN', { maximumFractionDigits: 0 });
    }
    /* Same, but 0 stays "0" (used for revenue totals) */
    fmtNum0(n) {
      var v = (n == null || n === '') ? 0 : Number(n);
      return v.toLocaleString('en-IN', { maximumFractionDigits: 0 });
    }

    /* ── Volume billing engine (ported from the O2C prototype pkg_oc_calc) ──
       line carries: rateType, rate, fixedAmount, baseline, mbgApplicable, mbg,
       deadbandApplicable, deadbandType, upPct, dnPct, arcRate, rrcRate,
       revenueCalcFrom, slabs:[{from,to,rate}], tiers:[{direction,from,to,unitRate,amount}] */
    computeVolBilling(line, volume) {
      var rateType = line.rateType || 'Flat';
      var baseline = line.baseline || 0;
      var mbgAppl  = line.mbgApplicable || 'No';
      var mbg      = (mbgAppl === 'Yes') ? (line.mbg != null ? line.mbg : null) : null;
      function applyMBG(rev) { return (mbg !== null && rev < mbg) ? mbg : rev; }
      function rnd(n) { return Math.round(n * 100) / 100; }
      var vol = (volume === null || volume === undefined) ? 0 : Number(volume);
      if (isNaN(vol)) vol = 0;

      if (rateType === 'Flat') {
        var rate = line.rate || 0;
        if ((line.deadbandApplicable || 'No') !== 'Yes') return applyMBG(rnd(vol * rate));
        var vup = baseline * (1 + (line.upPct || 0) / 100);
        var vlo = baseline * (1 - (line.dnPct || 0) / 100);
        if (line.deadbandType === 'Flat') {
          var base = rnd(vol * rate);
          var adj = 0;
          if (vol > vup) adj = rnd((vol - vup) * (line.arcRate || 0));
          else if (vol < vlo) adj = -rnd((vlo - vol) * (line.rrcRate || 0));
          return applyMBG(rnd(base + adj));
        }
        if (line.deadbandType === 'Tier Range Based') {
          /* Base = baseline × rate (committed revenue); tier flat amounts adjust on top */
          var base = rnd(baseline * rate);
          if (vol >= vlo && vol <= vup) return applyMBG(base);
          return applyMBG(rnd(base + this._tierAdj(line, vol, vup, vlo, baseline)));
        }
        /* Tier Based */
        var base = rnd(vol * rate);
        if (vol >= vlo && vol <= vup) return applyMBG(base);
        return applyMBG(rnd(base + this._tierAdj(line, vol, vup, vlo, baseline)));
      }

      if (rateType === 'Slab Incremental') {
        var t2 = 0;
        (line.slabs || []).forEach(function (s) {
          if (vol < s.from) return;
          var effTo = (s.to != null) ? s.to : vol;
          var units = Math.min(vol, effTo) - s.from + 1;
          if (units > 0) t2 += rnd(units * (s.rate || 0));
        });
        return applyMBG(rnd(t2));
      }

      if (rateType === 'Slab Bulk') {
        var slabRate = 0;
        (line.slabs || []).forEach(function (s) {
          if (vol >= s.from && (s.to == null || vol <= s.to)) slabRate = s.rate || 0;
        });
        return applyMBG(rnd(vol * slabRate));
      }

      if (rateType === 'Fixed Amount') {
        var fixed = line.fixedAmount || 0;
        if ((line.deadbandApplicable || 'No') !== 'Yes') return applyMBG(rnd(fixed));
        var vupF = baseline * (1 + (line.upPct || 0) / 100);
        var vloF = baseline * (1 - (line.dnPct || 0) / 100);
        if (line.deadbandType === 'Flat') {
          var adjF = 0;
          if (vol > vupF) adjF = rnd((vol - vupF) * (line.arcRate || 0));
          else if (vol < vloF) adjF = -rnd((vloF - vol) * (line.rrcRate || 0));
          return applyMBG(rnd(fixed + adjF));
        }
        /* Tier Based and Tier Range Based both use _tierAdj; base is always fixed */
        if (vol >= vloF && vol <= vupF) return applyMBG(rnd(fixed));
        return applyMBG(rnd(fixed + this._tierAdj(line, vol, vupF, vloF, baseline)));
      }

      return applyMBG(rnd(vol * (line.rate || 0)));
    }

    _tierAdj(line, vol, vup, vlo, baseline) {
      function rnd(n) { return Math.round(n * 100) / 100; }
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

      /* Tier Based: accumulate tier adjustments based on offset from deadband boundary */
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

    /* Rows for the main (list) table — one per volume line, totals across all months. */
    buildListRows(volLines, months) {
      var self = this;
      var mc = (months || []).length;
      return (volLines || []).map(function (line, i) {
        var firstKey = (line.months || [])[0];
        var ev = (firstKey && line.monthly[firstKey]) ? line.monthly[firstKey].v : null;
        var total = 0;
        (line.months || []).forEach(function (mk) {
          var m = line.monthly[mk] || {};
          /* Un-entered month contributes 0 — don't run deadband/billing on a blank estimate */
          total += (m.v == null) ? 0 : self.computeVolBilling(line, m.v);
        });
        return {
          line_id: line.line_id,
          line_idx: i,
          item_name: line.item_name || '—',
          unit_name: line.unit_name || '—',
          baseline_total: line.baseline || 0,
          est_volume: (ev == null ? null : Number(ev)),
          total_est_revenue: total
        };
      });
    }

    /* Rows for the month-wise detail table for one line (+ a Total row). */
    buildDetailRows(line, monthFilter) {
      var self = this;
      var rows = [];
      var totVol = 0, totRev = 0;
      (line.months || []).forEach(function (mk, i) {
        var m = (line.monthly && line.monthly[mk]) || { v: null };
        var ev = (m.v == null) ? null : Number(m.v);
        /* Un-entered month contributes 0 revenue (no deadband on a blank estimate) */
        var er = (ev == null) ? 0 : self.computeVolBilling(line, ev);
        totVol += (ev || 0);
        totRev += er;
        if (monthFilter && mk !== monthFilter) return;
        rows.push({
          rowKey: mk, seq: i + 1, monthLabel: (line.monthLabels || [])[i] || mk,
          rateType: line.rateType || 'Flat', baseline: line.baseline,
          est_volume: ev, est_revenue: er,
          actual_volume: null, actual_revenue: null, isTotal: false
        });
      });
      if (!monthFilter) {
        rows.push({
          rowKey: 'TOTAL', seq: null, monthLabel: 'Total', rateType: '', baseline: null,
          est_volume: totVol, est_revenue: totRev,
          actual_volume: null, actual_revenue: null, isTotal: true
        });
      }
      return rows;
    }

    /* Persist entered estimated volumes for this estimation (survives leaving/returning). */
    saveVolToSession(estId, volLines) {
      try {
        var map = {};
        (volLines || []).forEach(function (line) {
          map[line.line_id] = {};
          (line.months || []).forEach(function (mk) {
            var m = line.monthly[mk];
            if (m && m.v != null) map[line.line_id][mk] = { v: m.v, m: !!m.m };
          });
        });
        window.sessionStorage.setItem('volEst_' + estId, JSON.stringify(map));
      } catch (e) { /* sessionStorage unavailable — non-fatal */ }
    }
  }

  return MainRevenueEstimationVolumePage;
});
