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
        var ev = line.uniformVolume != null ? line.uniformVolume : null;
        var total = 0;
        var totalVol = 0;
        var hasAnyVol = false;
        (line.months || []).forEach(function (mk) {
          var m = line.monthly[mk] || {};
          total += (m.r != null ? m.r : 0);
          if (m.v != null) { hasAnyVol = true; totalVol += Number(m.v); }
        });
        var monthCount = (line.months || []).length;
        var firstV = ((line.monthly || {})[(line.months || [])[0]] || {}).v;
        var allSame = firstV != null && (line.months || []).every(function (mk) {
          var mv = line.monthly[mk] || {};
          return mv.v != null && Number(mv.v) === Number(firstV);
        });
        return {
          line_id: line.line_id,
          line_idx: i,
          item_name: line.item_name || '—',
          unit_name: line.unit_name || '—',
          baseline_total: line.baseline || 0,
          est_volume: (ev == null ? null : Number(ev)),
          mixed_volumes: (ev == null && hasAnyVol),
          months_differ: (hasAnyVol && !allSame),
          avg_volume: (hasAnyVol && monthCount) ? Math.round(totalVol / monthCount) : null,
          total_est_revenue: total
        };
      });
    }

    /* Rows for the month-wise detail table for one line (+ a Total row).
       estId is passed so the function can consult session storage as primary
       source — the VBCS proxy does not always reflect mutations made in the
       list-view uniform input before this is called. */
    buildDetailRows(line, monthFilter, estId) {
      var self = this;
      var sessLine = {};
      if (estId != null) {
        try {
          var sd = window.sessionStorage.getItem('volEst_' + estId);
          if (sd) { var all = JSON.parse(sd); sessLine = all[line.line_id] || {}; }
        } catch (e) {}
      }
      var rows = [];
      var totVol = 0, totRev = 0;
      (line.months || []).forEach(function (mk, i) {
        var m = (line.monthly && line.monthly[mk]) || { v: null, r: null };
        var se = sessLine[mk];
        var ev = (se && se.v != null) ? Number(se.v) : (m.v == null ? null : Number(m.v));
        var er = m.r != null ? m.r : (ev != null ? self.computeVolRevJS(ev, line) : null);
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
          if (line.uniformVolume != null) map[line.line_id].__uniform = line.uniformVolume;
          (line.months || []).forEach(function (mk) {
            var m = line.monthly[mk];
            if (m && m.v != null) map[line.line_id][mk] = { v: m.v, m: !!m.m };
          });
        });
        window.sessionStorage.setItem('volEst_' + estId, JSON.stringify(map));
      } catch (e) { /* sessionStorage unavailable — non-fatal */ }
    }

    /* Write a uniform volume for one line directly to session — bypasses VBCS proxy read-back.
       months may be an array of {key,label} objects (from $page.variables.months) or plain
       strings; both are handled. Always use $page.variables.months (project months) at the
       call site so the keys match what saveVolumesChain iterates. */
    saveUniformToSession(estId, lineId, months, v, rev) {
      try {
        var map = {};
        try { var s = window.sessionStorage.getItem('volEst_' + estId); if (s) map = JSON.parse(s); } catch (e2) {}
        map[lineId] = map[lineId] || {};
        /* __uniform remembers the value the user typed in the list cell, so the
           list keeps displaying it after month-wise edits and after Save+reload.
           Month keys are YYYY-MM strings, so this key can never collide. */
        if (v != null) map[lineId].__uniform = v; else delete map[lineId].__uniform;
        (months || []).forEach(function(m) {
          var mk = (m && typeof m === 'object' && m.key) ? m.key : String(m);
          if (v != null) map[lineId][mk] = { v: v, r: (rev != null ? rev : null), m: false };
          else delete map[lineId][mk];
        });
        window.sessionStorage.setItem('volEst_' + estId, JSON.stringify(map));
        console.log('[saveUniformToSession] lineId:', lineId, '| v:', v, '| r:', rev, '| keys:', Object.keys(map[lineId] || {}));
      } catch (e) { console.warn('[saveUniformToSession] error:', e); }
    }

    /* Write a single month's volume+revenue directly to session — bypasses VBCS proxy read-back.
       Called from the detail-view dEvTmpl handler. */
    saveMonthToSession(estId, lineId, monthKey, v, rev) {
      try {
        var map = {};
        try { var s = window.sessionStorage.getItem('volEst_' + estId); if (s) map = JSON.parse(s); } catch (e2) {}
        if (!map[lineId]) map[lineId] = {};
        if (v != null) map[lineId][monthKey] = { v: v, r: (rev != null ? rev : null), m: true };
        else delete map[lineId][monthKey];
        window.sessionStorage.setItem('volEst_' + estId, JSON.stringify(map));
        console.log('[saveMonthToSession] lineId:', lineId, '| mk:', monthKey, '| v:', v, '| r:', rev);
      } catch (e) { console.warn('[saveMonthToSession] error:', e); }
    }

    /* Update only the remembered typed-uniform value (__uniform) for one line,
       leaving the per-month entries untouched. */
    saveUniformMarkerToSession(estId, lineId, v) {
      try {
        var map = {};
        try { var s = window.sessionStorage.getItem('volEst_' + estId); if (s) map = JSON.parse(s); } catch (e2) {}
        if (!map[lineId]) map[lineId] = {};
        if (v != null) map[lineId].__uniform = v; else delete map[lineId].__uniform;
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
     * Self-contained: uses local closures only — no this._xxx calls so it is
     * safe in VBCS inline-handler context where `this` may not be the class instance.
     */
    computeVolRevJS(vol, line) {
      if (vol == null || vol === '' || Number(vol) <= 0) return 0;
      var v  = Number(vol);
      var rt = line.rateType          || 'Flat';
      var mA = line.mbgApplicable     || 'No';
      var mV = line.mbg;
      var db = line.deadbandApplicable || 'No';
      var dt = line.deadbandType       || null;

      function mbg(r) { return (mA === 'Yes' && mV != null && r < mV) ? mV : r; }
      function r2(x)  { return Math.round(x * 100) / 100; }

      /* ── Flat, no deadband ── */
      if (rt === 'Flat' && (db !== 'Yes' || !dt)) {
        return mbg(r2(v * (line.rate || 0)));
      }

      /* ── Flat + Flat deadband ── */
      if (rt === 'Flat' && dt === 'Flat') {
        var rcf  = line.revenueCalcFrom || 'Entered Volume';
        var vUp  = (line.baseline || 0) * (1 + (line.upPct  || 0) / 100);
        var vLo  = (line.baseline || 0) * (1 - (line.dnPct  || 0) / 100);
        var base = r2((rcf === 'Baseline Volume' ? (line.baseline || 0) : v) * (line.rate || 0));
        var adj  = v > vUp ?  r2((v - vUp) * (line.arcRate || 0))
                 : v < vLo ? -r2((vLo - v) * (line.rrcRate || 0)) : 0;
        return mbg(r2(base + adj));
      }

      /* ── Flat + Tier deadband (Tier Based / Tier Range Based) ── */
      if (rt === 'Flat' && (dt === 'Tier Based' || dt === 'Tier Range Based')) {
        var rcf2  = line.revenueCalcFrom || 'Deadband';
        var vUp2  = (line.baseline || 0) * (1 + (line.upPct  || 0) / 100);
        var vLo2  = (line.baseline || 0) * (1 - (line.dnPct  || 0) / 100);
        var base2 = r2(v * (line.rate || 0));
        if (v >= vLo2 && v <= vUp2) return mbg(base2);
        var isArc2 = v > vUp2;
        var ref2   = isArc2 ? (rcf2 === 'Baseline' ? (line.baseline || 0) : vUp2)
                            : (rcf2 === 'Baseline' ? (line.baseline || 0) : vLo2);
        var off2   = isArc2 ? v - ref2 : ref2 - v;
        var adj2   = 0;
        var range2 = dt === 'Tier Range Based';
        (line.tiers || []).forEach(function (t) {
          if ((isArc2 ? t.direction === 'ARC' : t.direction === 'RRC') === false) return;
          var fr = t.from == null ? 1 : t.from, to = t.to == null ? off2 : t.to;
          if (off2 < fr) return;
          var u = Math.min(off2, to) - fr + 1;
          if (u <= 0) return;
          var tr = range2 ? r2(t.amount || 0) : r2(u * (t.unitRate || 0));
          adj2 += isArc2 ? tr : -tr;
        });
        return mbg(r2(base2 + adj2));
      }

      /* ── Slab Incremental ── */
      if (rt === 'Slab Incremental') {
        var tot = 0;
        (line.slabs || []).forEach(function (s) {
          if (v < s.from) return;
          var to3 = s.to == null ? v : s.to;
          var u3  = Math.min(v, to3) - s.from + 1;
          if (u3 > 0) tot += r2(u3 * (s.rate || 0));
        });
        return mbg(tot);
      }

      /* ── Slab Bulk ── */
      if (rt === 'Slab Bulk') {
        var rate4 = 0;
        (line.slabs || []).some(function (s) {
          if (v >= s.from && (s.to == null || v <= s.to)) { rate4 = s.rate || 0; return true; }
        });
        return mbg(r2(v * rate4));
      }

      /* ── Fixed Amount, no deadband ── */
      if (rt === 'Fixed Amount' && (db !== 'Yes' || !dt)) {
        return mbg(r2(line.fixedAmount || 0));
      }

      /* ── Fixed Amount + Flat deadband ── */
      if (rt === 'Fixed Amount' && dt === 'Flat') {
        var vUp5 = (line.baseline || 0) * (1 + (line.upPct  || 0) / 100);
        var vLo5 = (line.baseline || 0) * (1 - (line.dnPct  || 0) / 100);
        var adj5 = v > vUp5 ?  r2((v - vUp5) * (line.arcRate || 0))
                 : v < vLo5 ? -r2((vLo5 - v) * (line.rrcRate || 0)) : 0;
        return mbg(r2((line.fixedAmount || 0) + adj5));
      }

      /* ── Fixed Amount + Tier deadband ── */
      if (rt === 'Fixed Amount' && (dt === 'Tier Based' || dt === 'Tier Range Based')) {
        var rcf6  = line.revenueCalcFrom || 'Deadband';
        var vUp6  = (line.baseline || 0) * (1 + (line.upPct  || 0) / 100);
        var vLo6  = (line.baseline || 0) * (1 - (line.dnPct  || 0) / 100);
        if (v >= vLo6 && v <= vUp6) return mbg(r2(line.fixedAmount || 0));
        var isArc6 = v > vUp6;
        var ref6   = isArc6 ? (rcf6 === 'Baseline' ? (line.baseline || 0) : vUp6)
                             : (rcf6 === 'Baseline' ? (line.baseline || 0) : vLo6);
        var off6   = isArc6 ? v - ref6 : ref6 - v;
        var adj6   = 0;
        var range6 = dt === 'Tier Range Based';
        (line.tiers || []).forEach(function (t) {
          if ((isArc6 ? t.direction === 'ARC' : t.direction === 'RRC') === false) return;
          var fr = t.from == null ? 1 : t.from, to = t.to == null ? off6 : t.to;
          if (off6 < fr) return;
          var u = Math.min(off6, to) - fr + 1;
          if (u <= 0) return;
          var tr = range6 ? r2(t.amount || 0) : r2(u * (t.unitRate || 0));
          adj6 += isArc6 ? tr : -tr;
        });
        return mbg(r2((line.fixedAmount || 0) + adj6));
      }

      return 0;
    }
  }

  return MainRevenueEstimationVolumePage;
});
