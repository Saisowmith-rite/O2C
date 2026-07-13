/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  /* Derive each ARC/RRC tier's volume band from its % Change, since the Rate
     Card screen never captures an explicit Volume From/To for tiers (from/to
     always arrive null here). % Change is validated at save time to be a
     whole multiple of Upside %/Downside %, so tier N covers the Nth
     baseline-width band beyond the deadband boundary. Mirrors
     pkg_oc_calc.compute_flat_tier_db in scripts/cumulative_scripts/02_packages.sql —
     keep both in sync if this changes. */
  function deriveTierBands(tiers, baseline, upPct, dnPct, vUp, vLo, useBLVol, rate) {
    var list = (tiers || []).map(function(t) { return { direction: t.direction, from: t.from, to: t.to, unitRate: t.unitRate, amount: t.amount, pct: t.pct }; });
    var maxArcPct = null, maxRrcPct = null;
    list.forEach(function(t) {
      if (t.from != null || t.pct == null) return;
      var dir = (t.direction || '').toUpperCase();
      if (dir === 'ARC') maxArcPct = (maxArcPct == null) ? t.pct : Math.max(maxArcPct, t.pct);
      else if (dir === 'RRC') maxRrcPct = (maxRrcPct == null) ? t.pct : Math.max(maxRrcPct, t.pct);
    });
    list.forEach(function(t) {
      if (t.from != null || t.pct == null) return;
      var dir = (t.direction || '').toUpperCase();
      if (dir === 'ARC' && upPct > 0) {
        var width = baseline * upPct / 100;
        var n = Math.round(t.pct / upPct);
        if (n >= 1) {
          t.from = vUp + (n - 1) * width + 1;
          if (t.pct !== maxArcPct) t.to = vUp + n * width;
        }
      } else if (dir === 'RRC' && dnPct > 0) {
        var widthR = baseline * dnPct / 100;
        var nR = Math.round(t.pct / dnPct);
        if (nR >= 1) {
          t.to = vLo - (nR - 1) * widthR;
          t.from = (t.pct === maxRrcPct) ? 1 : (vLo - nR * widthR + 1);
        }
      }
    });
    /* When counting from Baseline Volume, the zone between baseline and the
       boundary itself -- normally "free" inside the deadband -- must now be
       billed/credited at the plain Rate. Synthesize it as an extra tier. */
    if (useBLVol) {
      var gapArcWidth = vUp - baseline, gapRrcWidth = baseline - vLo;
      list.push({ direction: 'ARC', from: baseline + 1, to: vUp, unitRate: rate, amount: Math.round(gapArcWidth * rate * 100) / 100 });
      list.push({ direction: 'RRC', from: vLo + 1, to: baseline, unitRate: rate, amount: Math.round(gapRrcWidth * rate * 100) / 100 });
    }
    return list;
  }

  /* Derive each ARC/RRC tier's volume band by ORDER (tierNo), not by dividing
     % Change by Upside/Downside % -- used for Fixed Amount + Tier deadband
     only. Fixed Amount has no per-unit Rate to auto-bill the baseline-to-
     boundary gap at (unlike Flat Rate, see deriveTierBands above), so under
     Revenue Calc From = Baseline Volume the user adds an extra leading tier
     to cover it -- and that tier's % Change commonly duplicates the next
     tier's (e.g. both "10%"), which breaks % Change-based positioning (both
     would map to the same band). Ordering by tierNo sidesteps that entirely.
     Mirrors pkg_oc_calc.compute_fixed_tier_db -- keep both in sync. */
  function deriveFixedTierBands(tiers, baseline, upPct, dnPct, vUp, vLo) {
    var list = (tiers || []).map(function(t) { return { direction: t.direction, from: t.from, to: t.to, tierNo: t.tierNo, unitRate: t.unitRate, amount: t.amount, pct: t.pct }; });
    var arc = list.filter(function(t) { return t.from == null && t.pct != null && (t.direction || '').toUpperCase() === 'ARC'; })
                  .sort(function(a, b) { return (a.tierNo || 0) - (b.tierNo || 0); });
    var rrc = list.filter(function(t) { return t.from == null && t.pct != null && (t.direction || '').toUpperCase() === 'RRC'; })
                  .sort(function(a, b) { return (a.tierNo || 0) - (b.tierNo || 0); });
    if (upPct > 0) {
      var width = baseline * upPct / 100;
      arc.forEach(function(t, idx) {
        var k = idx + 1;
        t.from = vUp + (k - 1) * width + 1;
        if (k !== arc.length) t.to = vUp + k * width;
      });
    }
    if (dnPct > 0) {
      var widthR = baseline * dnPct / 100;
      rrc.forEach(function(t, idx) {
        var k = idx + 1;
        t.to = vLo - (k - 1) * widthR;
        t.from = (k === rrc.length) ? 1 : (vLo - k * widthR + 1);
      });
    }
    return list;
  }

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

      /* ── Flat + Flat deadband ──
         Base is always baseline x rate (take-or-pay), same as Flat+Tier.
         ARC/RRC Unit Rate are reductions off the plain Rate, not the
         excess/shortfall rate itself. revenue_calc_from switches the
         ARC/RRC reference point (matches pkg_oc_calc.compute_flat_flat_db). */
      if (rt === 'Flat' && dt === 'Flat') {
        var useBLVol7 = (line.revenueCalcFrom || '').indexOf('Baseline') !== -1;
        var vUp  = (line.baseline || 0) * (1 + (line.upPct  || 0) / 100);
        var vLo  = (line.baseline || 0) * (1 - (line.dnPct  || 0) / 100);
        var base = r2((line.baseline || 0) * (line.rate || 0));
        var refArc7 = useBLVol7 ? (line.baseline || 0) : vUp;
        var refRrc7 = useBLVol7 ? (line.baseline || 0) : vLo;
        var effArc7 = (line.rate || 0) - (line.arcRate || 0);
        var effRrc7 = (line.rate || 0) - (line.rrcRate || 0);
        var adj  = v > vUp ?  r2((v - refArc7) * effArc7)
                 : v < vLo ? -r2((refRrc7 - v) * effRrc7) : 0;
        return mbg(r2(base + adj));
      }

      /* ── Flat + Tier deadband (Tier Based / Tier Range Based) ──
         Base is always baseline x rate (take-or-pay), same as Flat+Flat
         deadband — matches pkg_oc_calc.compute_flat_tier_db. Tier bands are
         derived from % Change since Volume From/To are never captured by
         the Rate Card screen (see deriveTierBands above). */
      if (rt === 'Flat' && (dt === 'Tier Based' || dt === 'Tier Range Based')) {
        var useBLVol2 = (line.revenueCalcFrom || '').indexOf('Baseline') !== -1;
        var vUp2  = (line.baseline || 0) * (1 + (line.upPct  || 0) / 100);
        var vLo2  = (line.baseline || 0) * (1 - (line.dnPct  || 0) / 100);
        var base2 = r2((line.baseline || 0) * (line.rate || 0));
        if (v >= vLo2 && v <= vUp2) return mbg(base2);
        var isArc2 = v > vUp2;
        var adj2   = 0;
        var range2 = dt === 'Tier Range Based';
        var bands2 = deriveTierBands(line.tiers, line.baseline || 0, line.upPct || 0, line.dnPct || 0, vUp2, vLo2, useBLVol2, line.rate || 0);
        bands2.forEach(function (t) {
          if ((isArc2 ? t.direction === 'ARC' : t.direction === 'RRC') === false) return;
          if (t.from == null) return;
          /* Tier Range Based is a single bulk match -- the volume must fall
             strictly WITHIN [from,to], not merely clear "from". The per-unit
             math below (u/uR) is for Tier Based accumulation only; reusing
             its ">from" gate for range mode let every tier below the true
             match also "match" and sum its amount in (e.g. volume past
             Tier 1's upper bound still counted Tier 1's amount). */
          if (range2) {
            if (v >= t.from && (t.to == null || v <= t.to)) {
              adj2 += isArc2 ? r2(t.amount || 0) : -r2(t.amount || 0);
            }
            return;
          }
          if (isArc2) {
            var effTo = t.to != null ? t.to : v;
            if (v < t.from) return;
            var u = Math.min(v, effTo) - t.from + 1;
            if (u <= 0) return;
            adj2 += r2(u * (t.unitRate || 0));
          } else {
            var effToR = t.to != null ? t.to : vLo2;
            var uR = Math.min(effToR, vLo2) - Math.max(v, t.from - 1);
            if (uR <= 0) return;
            adj2 -= r2(uR * (t.unitRate || 0));
          }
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

      /* ── Fixed Amount + Flat deadband ──
         ARC/RRC Unit Rate are reductions off the plain Rate (same as
         Flat+Flat), and revenue_calc_from switches the reference point
         (matches pkg_oc_calc.compute_fixed_flat_db). */
      if (rt === 'Fixed Amount' && dt === 'Flat') {
        var useBLVol5 = (line.revenueCalcFrom || '').indexOf('Baseline') !== -1;
        var vUp5 = (line.baseline || 0) * (1 + (line.upPct  || 0) / 100);
        var vLo5 = (line.baseline || 0) * (1 - (line.dnPct  || 0) / 100);
        var refArc5 = useBLVol5 ? (line.baseline || 0) : vUp5;
        var refRrc5 = useBLVol5 ? (line.baseline || 0) : vLo5;
        var effArc5 = (line.rate || 0) - (line.arcRate || 0);
        var effRrc5 = (line.rate || 0) - (line.rrcRate || 0);
        var adj5 = v > vUp5 ?  r2((v - refArc5) * effArc5)
                 : v < vLo5 ? -r2((refRrc5 - v) * effRrc5) : 0;
        return mbg(r2((line.fixedAmount || 0) + adj5));
      }

      /* ── Fixed Amount + Tier deadband ──
         Tier bands are derived by ORDER (tierNo), not by dividing % Change
         (see deriveFixedTierBands above). No separate flat-rate gap tier
         here -- Fixed Amount has no per-unit Rate to bill that zone at.
         Instead, when Revenue Calc From = Baseline Volume, the whole ladder
         is re-anchored to start right after Baseline (instead of right
         after the deadband boundary), so Tier 1 itself absorbs the
         baseline-to-boundary gap at its own tier rate
         (matches pkg_oc_calc.compute_fixed_tier_db). */
      if (rt === 'Fixed Amount' && (dt === 'Tier Based' || dt === 'Tier Range Based')) {
        var useBLVol6 = (line.revenueCalcFrom || '').indexOf('Baseline') !== -1;
        var vUp6  = (line.baseline || 0) * (1 + (line.upPct  || 0) / 100);
        var vLo6  = (line.baseline || 0) * (1 - (line.dnPct  || 0) / 100);
        if (v >= vLo6 && v <= vUp6) return mbg(r2(line.fixedAmount || 0));
        var isArc6 = v > vUp6;
        var adj6   = 0;
        var range6 = dt === 'Tier Range Based';
        var anchorUp6 = useBLVol6 ? (line.baseline || 0) : vUp6;
        var anchorLo6 = useBLVol6 ? (line.baseline || 0) : vLo6;
        var bands6 = deriveFixedTierBands(line.tiers, line.baseline || 0, line.upPct || 0, line.dnPct || 0, anchorUp6, anchorLo6);
        bands6.forEach(function (t) {
          if ((isArc6 ? t.direction === 'ARC' : t.direction === 'RRC') === false) return;
          if (t.from == null) return;
          /* Tier Range Based is a single bulk match -- the volume must fall
             strictly WITHIN [from,to], not merely clear "from" (see the
             matching comment on the Flat + Tier deadband branch above,
             where this exact bug was caught via live testing). */
          if (range6) {
            if (v >= t.from && (t.to == null || v <= t.to)) {
              adj6 += isArc6 ? r2(t.amount || 0) : -r2(t.amount || 0);
            }
            return;
          }
          if (isArc6) {
            var effTo6 = t.to != null ? t.to : v;
            if (v < t.from) return;
            var u6 = Math.min(v, effTo6) - t.from + 1;
            if (u6 <= 0) return;
            adj6 += r2(u6 * (t.unitRate || 0));
          } else {
            var effToR6 = t.to != null ? t.to : anchorLo6;
            var uR6 = Math.min(effToR6, anchorLo6) - Math.max(v, t.from - 1);
            if (uR6 <= 0) return;
            adj6 -= r2(uR6 * (t.unitRate || 0));
          }
        });
        return mbg(r2((line.fixedAmount || 0) + adj6));
      }

      return 0;
    }
  }

  return MainRevenueEstimationVolumePage;
});
