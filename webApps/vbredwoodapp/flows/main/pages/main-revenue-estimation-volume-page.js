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

    /* Compute estimated revenue for a single month given volume and line rate config.
       Used for live preview before save; backend is authoritative after save.
       Returns null for rate types that require backend computation (ARC/RRC/Tier). */
    computeLineRevenue(line, v) {
      if (v == null || isNaN(v) || v < 0) return null;
      var rt = (line.rateType || 'Flat').toLowerCase();
      if (rt === 'flat') {
        return Math.round(v * (line.rate || 0) * 100) / 100;
      }
      if (rt === 'fixed') {
        return Math.round((line.fixedAmount || 0) * 100) / 100;
      }
      if (rt === 'slab') {
        var slabs = line.slabs || [];
        for (var i = 0; i < slabs.length; i++) {
          var s = slabs[i];
          if (v >= s.from && (s.to == null || v <= s.to)) {
            return Math.round(v * (s.rate || 0) * 100) / 100;
          }
        }
        return null;
      }
      return null; // ARC/RRC/Tier — backend-only
    }

    /* Rows for the main (list) table — one per volume line, totals across all months. */
    buildListRows(volLines, months) {
      var self = this;
      return (volLines || []).map(function (line, i) {
        var firstKey = (line.months || [])[0];
        var ev = (firstKey && line.monthly[firstKey]) ? line.monthly[firstKey].v : null;
        var total = 0;
        (line.months || []).forEach(function (mk) {
          var m = line.monthly[mk] || {};
          var r = m.r != null ? m.r : (m.v != null ? self.computeLineRevenue(line, m.v) : 0);
          total += (r != null ? r : 0);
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
        var m = (line.monthly && line.monthly[mk]) || { v: null, r: null };
        var ev = (m.v == null) ? null : Number(m.v);
        var er = m.r != null ? m.r : (ev != null ? self.computeLineRevenue(line, ev) : null);
        totVol += (ev || 0);
        totRev += (er != null ? er : 0);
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

    /* Persist entered estimated volumes/revenue for this estimation (survives leaving/returning). */
    saveVolToSession(estId, volLines) {
      try {
        var map = {};
        (volLines || []).forEach(function (line) {
          map[line.line_id] = {};
          (line.months || []).forEach(function (mk) {
            var m = line.monthly[mk];
            if (m && m.v != null) map[line.line_id][mk] = { v: m.v, r: m.r, m: !!m.m };
          });
        });
        window.sessionStorage.setItem('volEst_' + estId, JSON.stringify(map));
      } catch (e) { /* sessionStorage unavailable — non-fatal */ }
    }
  }

  return MainRevenueEstimationVolumePage;
});
