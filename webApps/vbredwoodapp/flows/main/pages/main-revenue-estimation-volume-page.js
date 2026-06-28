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

    /* Rows for the main (list) table — one per volume line, totals across all months. */
    buildListRows(volLines, months) {
      return (volLines || []).map(function (line, i) {
        var firstKey = (line.months || [])[0];
        var ev = (firstKey && line.monthly[firstKey]) ? line.monthly[firstKey].v : null;
        var total = 0;
        (line.months || []).forEach(function (mk) {
          var m = line.monthly[mk] || {};
          total += (m.r != null ? m.r : 0);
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
      var rows = [];
      var totVol = 0, totRev = 0;
      (line.months || []).forEach(function (mk, i) {
        var m = (line.monthly && line.monthly[mk]) || { v: null, r: null };
        var ev = (m.v == null) ? null : Number(m.v);
        var er = m.r != null ? m.r : null;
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

    // ── Revenue Calculation Engine ─────────────────────────────────────────────
    // JS port of PL/SQL pkg_oc_calc — same formulas, same rounding (2dp).
    // All 10 volume billing cases (RULE-VB-C01 to C10).
    // Note: quarterly_adhoc sums are not applied here; server recomputes on Save.

    /* Apply MBG floor — RULE-VB-C10 */
    _mbg(calcRev, mbgApplicable, mbg) {
      if (mbgApplicable === 'Yes' && mbg != null && calcRev < mbg) return mbg;
      return calcRev;
    }

    /* Case 1 — Flat, no deadband: volume × rate */
    _flat(vol, rate, mbgApplicable, mbg) {
      return this._mbg(Math.round(vol * (rate || 0) * 100) / 100, mbgApplicable, mbg);
    }

    /* Case 2 — Slab Incremental: units in each slab at that slab's rate */
    _slabIncr(vol, slabs, mbgApplicable, mbg) {
      var total = 0;
      for (var i = 0; i < slabs.length; i++) {
        var s = slabs[i];
        if (vol < s.from) break;
        var effTo = (s.to == null) ? vol : s.to;
        var units = Math.min(vol, effTo) - s.from + 1;
        if (units > 0) total += Math.round(units * (s.rate || 0) * 100) / 100;
      }
      return this._mbg(total, mbgApplicable, mbg);
    }

    /* Case 3 — Slab Bulk: find the matching slab, apply its rate to total volume */
    _slabBulk(vol, slabs, mbgApplicable, mbg) {
      var rate = 0;
      for (var i = 0; i < slabs.length; i++) {
        var s = slabs[i];
        if (vol >= s.from && (s.to == null || vol <= s.to)) { rate = s.rate || 0; break; }
      }
      return this._mbg(Math.round(vol * rate * 100) / 100, mbgApplicable, mbg);
    }

    /* Case 4c — Fixed Amount, no deadband: always returns fixed_amount */
    _fixedNoDb(vol, fixed, mbgApplicable, mbg) {
      return this._mbg(Math.round((fixed || 0) * 100) / 100, mbgApplicable, mbg);
    }

    /* Case 4b — Fixed Amount + Flat deadband: fixed ± ARC/RRC adjustment */
    _fixedFlatDb(vol, fixed, baseline, upPct, dnPct, arcRate, rrcRate, mbgApplicable, mbg) {
      var vUp = (baseline || 0) * (1 + (upPct || 0) / 100);
      var vLo = (baseline || 0) * (1 - (dnPct || 0) / 100);
      var adj = 0;
      if      (vol > vUp) adj =  Math.round((vol - vUp) * (arcRate || 0) * 100) / 100;
      else if (vol < vLo) adj = -Math.round((vLo - vol) * (rrcRate || 0) * 100) / 100;
      return this._mbg(Math.round(((fixed || 0) + adj) * 100) / 100, mbgApplicable, mbg);
    }

    /* Cases 4a / 4a-range — Fixed Amount + Tier deadband */
    _fixedTierDb(vol, fixed, baseline, upPct, dnPct, tiers, rangeBased, revenueCalcFrom, mbgApplicable, mbg) {
      var vUp = (baseline || 0) * (1 + (upPct || 0) / 100);
      var vLo = (baseline || 0) * (1 - (dnPct || 0) / 100);
      var isArc;
      if      (vol > vUp) isArc = true;
      else if (vol < vLo) isArc = false;
      else return this._mbg(Math.round((fixed || 0) * 100) / 100, mbgApplicable, mbg);

      var refArc = (revenueCalcFrom === 'Baseline') ? (baseline || 0) : vUp;
      var refRrc = (revenueCalcFrom === 'Baseline') ? (baseline || 0) : vLo;
      var offset = isArc ? vol - refArc : refRrc - vol;
      var adj = 0;

      for (var i = 0; i < tiers.length; i++) {
        var t = tiers[i];
        var dirMatch = isArc ? t.direction === 'ARC' : t.direction === 'RRC';
        if (!dirMatch) continue;
        var from  = (t.from  == null) ? 1      : t.from;
        var effTo = (t.to    == null) ? offset : t.to;
        if (offset >= from) {
          var units = Math.min(offset, effTo) - from + 1;
          if (units > 0) {
            var tierRev = rangeBased
              ? Math.round((t.amount   || 0) * 100) / 100
              : Math.round(units * (t.unitRate || 0) * 100) / 100;
            adj += isArc ? tierRev : -tierRev;
            if (t.to == null) break;
          }
        }
      }
      return this._mbg(Math.round(((fixed || 0) + adj) * 100) / 100, mbgApplicable, mbg);
    }

    /* Case 5b — Flat Rate + Flat deadband: base billing ± ARC/RRC */
    _flatFlatDb(vol, rate, baseline, upPct, dnPct, arcRate, rrcRate, revenueCalcFrom, mbgApplicable, mbg) {
      var vUp  = (baseline || 0) * (1 + (upPct || 0) / 100);
      var vLo  = (baseline || 0) * (1 - (dnPct || 0) / 100);
      var base = Math.round(
        ((revenueCalcFrom === 'Baseline Volume') ? (baseline || 0) : vol) * (rate || 0) * 100) / 100;
      var adj = 0;
      if      (vol > vUp) adj =  Math.round((vol - vUp) * (arcRate || 0) * 100) / 100;
      else if (vol < vLo) adj = -Math.round((vLo - vol) * (rrcRate || 0) * 100) / 100;
      return this._mbg(Math.round((base + adj) * 100) / 100, mbgApplicable, mbg);
    }

    /* Cases 5a / 5c — Flat Rate + Tier deadband: base = vol × rate + tier adjustments */
    _flatTierDb(vol, rate, baseline, upPct, dnPct, tiers, rangeBased, revenueCalcFrom, mbgApplicable, mbg) {
      var vUp  = (baseline || 0) * (1 + (upPct || 0) / 100);
      var vLo  = (baseline || 0) * (1 - (dnPct || 0) / 100);
      var base = Math.round(vol * (rate || 0) * 100) / 100;
      var isArc;
      if      (vol > vUp) isArc = true;
      else if (vol < vLo) isArc = false;
      else return this._mbg(base, mbgApplicable, mbg);

      var refArc = (revenueCalcFrom === 'Baseline') ? (baseline || 0) : vUp;
      var refRrc = (revenueCalcFrom === 'Baseline') ? (baseline || 0) : vLo;
      var offset = isArc ? vol - refArc : refRrc - vol;
      var adj = 0;

      for (var i = 0; i < tiers.length; i++) {
        var t = tiers[i];
        var dirMatch = isArc ? t.direction === 'ARC' : t.direction === 'RRC';
        if (!dirMatch) continue;
        var from  = (t.from  == null) ? 1      : t.from;
        var effTo = (t.to    == null) ? offset : t.to;
        if (offset >= from) {
          var units = Math.min(offset, effTo) - from + 1;
          if (units > 0) {
            var tierRev = rangeBased
              ? Math.round((t.amount   || 0) * 100) / 100
              : Math.round(units * (t.unitRate || 0) * 100) / 100;
            adj += isArc ? tierRev : -tierRev;
            if (t.to == null) break;
          }
        }
      }
      return this._mbg(Math.round((base + adj) * 100) / 100, mbgApplicable, mbg);
    }

    /**
     * Compute estimated revenue for a volume on a loaded volLine config.
     * Dispatches to the correct pkg_oc_calc case based on rateType + deadbandType.
     * Called live from on-value-changed handlers for instant feedback.
     */
    computeVolRevJS(vol, line) {
      if (vol == null || vol === '' || Number(vol) <= 0) return 0;
      var v  = Number(vol);
      var rt = line.rateType || 'Flat';
      var mA = line.mbgApplicable || 'No';
      var mV = line.mbg;
      var db = line.deadbandApplicable || 'No';
      var dt = line.deadbandType || null;

      if (rt === 'Flat') {
        if (db !== 'Yes' || !dt) {
          return this._flat(v, line.rate, mA, mV);
        } else if (dt === 'Flat') {
          return this._flatFlatDb(v, line.rate, line.baseline, line.upPct, line.dnPct,
                                  line.arcRate, line.rrcRate,
                                  line.revenueCalcFrom || 'Entered Volume', mA, mV);
        } else {
          return this._flatTierDb(v, line.rate, line.baseline, line.upPct, line.dnPct,
                                  line.tiers || [], dt === 'Tier Range Based',
                                  line.revenueCalcFrom || 'Deadband', mA, mV);
        }
      } else if (rt === 'Slab Incremental') {
        return this._slabIncr(v, line.slabs || [], mA, mV);
      } else if (rt === 'Slab Bulk') {
        return this._slabBulk(v, line.slabs || [], mA, mV);
      } else if (rt === 'Fixed Amount') {
        if (db !== 'Yes' || !dt) {
          return this._fixedNoDb(v, line.fixedAmount, mA, mV);
        } else if (dt === 'Flat') {
          return this._fixedFlatDb(v, line.fixedAmount, line.baseline, line.upPct, line.dnPct,
                                   line.arcRate, line.rrcRate, mA, mV);
        } else {
          return this._fixedTierDb(v, line.fixedAmount, line.baseline, line.upPct, line.dnPct,
                                   line.tiers || [], dt === 'Tier Range Based',
                                   line.revenueCalcFrom || 'Deadband', mA, mV);
        }
      }
      return 0;
    }
  }

  return MainRevenueEstimationVolumePage;
});
