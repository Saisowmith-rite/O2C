/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';
  var MONTH_NAMES = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  function pad2(n) { return (n < 10 ? '0' : '') + n; }
  function rnd(n) { return Math.round(n * 100) / 100; }
  function num(v) { return (v == null || v === '') ? 0 : Number(v) || 0; }
  function fmt(n) { var x = Number(n); return isNaN(x) ? String(n) : x.toLocaleString('en-IN', { maximumFractionDigits: 2, minimumFractionDigits: 0 }); }

  function buildFormulaStr(ln) {
    var rt  = (ln.rateType || 'Flat').trim();
    var db  = ln.deadbandApplicable === 'Yes';
    var dbT = (ln.deadbandType || 'Flat').trim();
    var bl  = num(ln.baselineVolume);
    var up  = num(ln.upsidePct);
    var dn  = num(ln.downsidePct);
    var vup = db ? Math.round(bl * (1 + up / 100) * 100) / 100 : 0;
    var vlo = db ? Math.round(bl * (1 - dn / 100) * 100) / 100 : 0;
    var lines = [];

    if (rt === 'Flat' || rt === 'Flat Rate') {
      var r = fmt(num(ln.rate));
      lines.push(ln.revenueCalcFrom === 'Baseline Volume'
        ? 'Revenue = Baseline(' + fmt(bl) + ') × ' + r
        : 'Revenue = Vol × ' + r);
    } else if (rt === 'Fixed Amount') {
      lines.push('Revenue = ' + fmt(num(ln.fixedAmount)));
    } else if (rt === 'Slab Incremental') {
      lines.push('Revenue = Σ [ band_units × band_rate ]');
      (ln.slabs || []).forEach(function(s, si) {
        var fr = s.volumeFrom != null ? fmt(Number(s.volumeFrom)) : '1';
        var to = s.volumeTo   != null ? fmt(Number(s.volumeTo))   : '∞';
        lines.push('  Band ' + (si + 1) + ': ' + fr + ' – ' + to + ' units @ ' + fmt(num(s.slabRate)));
      });
    } else if (rt === 'Slab Bulk') {
      lines.push('Revenue = Vol × rate (of matched slab band)');
      (ln.slabs || []).forEach(function(s, si) {
        var fr = s.volumeFrom != null ? fmt(Number(s.volumeFrom)) : '1';
        var to = s.volumeTo   != null ? fmt(Number(s.volumeTo))   : '∞';
        lines.push('  Band ' + (si + 1) + ': ' + fr + ' – ' + to + ' @ ' + fmt(num(s.slabRate)));
      });
    }

    if (db) {
      var bandLine = '  Deadband: ' + fmt(vlo) + ' – ' + fmt(vup)
                   + '  (BL ' + fmt(bl) + ' −' + dn + '% / +' + up + '%)';
      if (dbT === 'Flat') {
        lines.push('ARC (Vol > ' + fmt(vup) + '): Revenue += (Vol − ' + fmt(vup) + ') × ' + fmt(num(ln.arcUnitRate)));
        lines.push('RRC (Vol < ' + fmt(vlo) + '): Revenue −= (' + fmt(vlo) + ' − Vol) × ' + fmt(num(ln.rrcUnitRate)));
      } else {
        var arcT = (ln.tiers || []).filter(function(t) { return (t.direction || '').toUpperCase() === 'ARC'; });
        var rrcT = (ln.tiers || []).filter(function(t) { return (t.direction || '').toUpperCase() === 'RRC'; });
        var tl = dbT === 'Tier Range Based' ? 'range' : 'tier';
        lines.push('ARC (Vol > ' + fmt(vup) + '): Revenue += Σ excess_units × ARC_' + tl + '_rate');
        arcT.forEach(function(t) {
          lines.push('  ARC ' + tl + ': excess ' + fmt(num(t.volumeFrom)) + '–' + (t.volumeTo != null ? fmt(Number(t.volumeTo)) : '∞') + ' @ ' + fmt(num(t.tierUnitRate)));
        });
        lines.push('RRC (Vol < ' + fmt(vlo) + '): Revenue −= Σ deficit_units × RRC_' + tl + '_rate');
        rrcT.forEach(function(t) {
          lines.push('  RRC ' + tl + ': deficit ' + fmt(num(t.volumeFrom)) + '–' + (t.volumeTo != null ? fmt(Number(t.volumeTo)) : '∞') + ' @ ' + fmt(num(t.tierUnitRate)));
        });
      }
      lines.push(bandLine);
    }

    if (ln.mbgApplicable === 'Yes') {
      lines.push('Revenue = max(Revenue, MBG floor ' + fmt(num(ln.mbgAmount)) + ')');
    }

    return lines.join('\n');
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
      list.push({ direction: 'ARC', from: baseline + 1, to: vUp, unitRate: rate, amount: rnd(gapArcWidth * rate) });
      list.push({ direction: 'RRC', from: vLo + 1, to: baseline, unitRate: rate, amount: rnd(gapRrcWidth * rate) });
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
     Mirrors pkg_oc_calc.compute_fixed_tier_db and main-revenue-estimation-
     volume-page.js's deriveFixedTierBands -- keep all three in sync. */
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

  /* Extended billing engine — covers all 18 rate-type × deadband scenarios */
  function computeVolDetail(line, volume) {
    var rateType = (line.rateType || 'Flat').trim();
    var baseline = line.baseline || 0;
    var mbgAmt   = (line.mbgApplicable === 'Yes') ? (line.mbg != null ? num(line.mbg) : null) : null;
    var vol      = (volume == null) ? 0 : Number(volume);
    if (isNaN(vol)) vol = 0;

    var dbApplicable = (line.deadbandApplicable || 'No') === 'Yes';
    var dbType       = (line.deadbandType || 'Flat').trim();      // 'Flat' | 'Tier Based' | 'Tier Range Based'
    /* 'From Deadband volume' → DBVol: adj starts at vUp/vLo boundary
       'From Baseline Volume' → BLVol: adj starts at baseline (includes deadband zone) */
    var useBLVol = (line.deadbandCalcBasis || '').indexOf('Baseline') !== -1;

    var vup = dbApplicable ? rnd(baseline * (1 + (line.upPct || 0) / 100)) : null;
    var vlo = dbApplicable ? rnd(baseline * (1 - (line.dnPct || 0) / 100)) : null;

    var zone = '—';
    if (dbApplicable && vup != null && vlo != null) {
      zone = vol > vup ? 'ARC' : vol < vlo ? 'RRC' : 'Within Band';
    }

    var base = 0, adj = 0, total = 0;
    var base_formula = '—';
    var adj_formula  = dbApplicable ? 'Within Band → 0' : 'No Deadband';

    /* ── BASE REVENUE ─────────────────────────────────────────────────── */
    if (rateType === 'Flat' || rateType === 'Flat Rate') {
      var rate    = line.rate || 0;
      /* Base is always baseline × rate when deadband is active.
         revenueCalcFrom controls where ARC/RRC reference starts, not the base. */
      base = rnd((dbApplicable ? baseline : vol) * rate);
      base_formula = dbApplicable
        ? 'Baseline(' + fmt(baseline) + ') × ' + fmt(rate) + ' = ' + fmt(base)
        : 'Vol(' + fmt(vol) + ') × ' + fmt(rate) + ' = ' + fmt(base);

    } else if (rateType === 'Fixed Amount') {
      base = num(line.fixedAmount);
      base_formula = 'Fixed Amt = ' + fmt(base);

    } else if (rateType === 'Slab Incremental') {
      var t2 = 0, slabParts = [];
      (line.slabs || []).forEach(function(s, si) {
        if (vol < s.from) return;
        var effTo = (s.to != null) ? s.to : vol;
        var u = Math.min(vol, effTo) - s.from + 1;
        if (u > 0) {
          var amt = rnd(u * (s.rate || 0));
          t2 += amt;
          slabParts.push((si === 0 ? 'First ' : 'Next ') + fmt(u) + ' units @ ' + fmt(s.rate) + ' = ' + fmt(amt));
        }
      });
      total = base = rnd(t2);
      base_formula = slabParts.length ? slabParts.join('; ') + ' → Total: ' + fmt(total) : 'Slab Incr = ' + fmt(total);

    } else if (rateType === 'Slab Bulk') {
      var sr = 0, slabLabel = '—';
      (line.slabs || []).forEach(function(s) {
        if (vol >= s.from && (s.to == null || vol <= s.to)) {
          sr = s.rate || 0;
          slabLabel = s.to != null ? (fmt(s.from) + '–' + fmt(s.to)) : ('≥' + fmt(s.from));
        }
      });
      total = base = rnd(vol * sr);
      base_formula = 'Vol ' + fmt(vol) + ' in slab [' + slabLabel + '] → all ' + fmt(vol) + ' × ' + fmt(sr) + ' = ' + fmt(total);

    } else {
      total = base = rnd(vol * (line.rate || 0));
      base_formula = 'Vol(' + fmt(vol) + ') × ' + fmt(line.rate || 0) + ' = ' + fmt(total);
    }

    /* ── DEADBAND ADJUSTMENT (Flat Rate & Fixed Amount only) ──────────── */
    if (dbApplicable && (rateType === 'Flat' || rateType === 'Flat Rate' || rateType === 'Fixed Amount')) {
      /* Adjustment start points differ by calc basis */
      var arcStart = useBLVol ? baseline : vup; // ARC: from baseline (BLVol) or from vUp (DBVol)
      var rrcStart = useBLVol ? baseline : vlo; // RRC: from baseline (BLVol) or from vLo (DBVol)
      /* Fixed Amount has no per-unit Rate to auto-bill the Baseline-to-
         boundary gap at, so it uses order (tierNo) based positioning instead
         of % Change division -- see deriveFixedTierBands above. */
      var derivedTiers = rateType === 'Fixed Amount'
        ? deriveFixedTierBands(line.tiers, baseline, line.upPct || 0, line.dnPct || 0, useBLVol ? baseline : vup, useBLVol ? baseline : vlo)
        : deriveTierBands(line.tiers, baseline, line.upPct || 0, line.dnPct || 0, vup, vlo, useBLVol, line.rate || 0);

      if (zone === 'ARC') {
        var excess = rnd(vol - arcStart);
        var basisLbl = useBLVol ? 'Vol−BL(' + fmt(baseline) + ')' : 'Vol−vUp(' + fmt(vup) + ')';

        if (dbType === 'Flat') {
          /* ARC Unit Rate is a reduction off the plain Rate, not the excess
             rate itself -- e.g. Rate=50, ARC Unit Rate=11 -> excess billed
             at 39/unit. */
          var effArcRate = (line.rate || 0) - (line.arcRate || 0);
          adj = rnd(excess * effArcRate);
          adj_formula = '(' + fmt(vol) + ' − ' + (useBLVol ? 'Baseline(' + fmt(baseline) + ')' : 'vUp(' + fmt(vup) + ')') + ') × (Rate(' + fmt(line.rate) + ') − ARC_Unit_Rate(' + fmt(line.arcRate) + ')=' + fmt(effArcRate) + ') = +' + fmt(adj);

        } else if (dbType === 'Tier Based') {
          /* Each tier covers its own absolute volume band — only the units of
             `vol` that actually fall inside that band are billed at its rate. */
          var arcTiers = derivedTiers.filter(function(t) { return (t.direction || '').toUpperCase() === 'ARC'; });
          var parts = [];
          arcTiers.forEach(function(t) {
            if (t.from == null || vol < t.from) return;
            var effTo = t.to != null ? t.to : vol;
            var u = Math.min(vol, effTo) - t.from + 1;
            if (u > 0) { adj += rnd(u * t.unitRate); parts.push(fmt(u) + ' @ ' + fmt(t.unitRate) + ' = ' + fmt(rnd(u * t.unitRate))); }
          });
          adj_formula = basisLbl + ' excess=' + fmt(excess) + ' → ' + (parts.join(' + ') || '0');

        } else if (dbType === 'Tier Range Based') {
          /* Bulk: all excess units at the rate of whichever tier vol falls in */
          var arcTiersR = derivedTiers.filter(function(t) { return (t.direction || '').toUpperCase() === 'ARC'; });
          var mT = null;
          arcTiersR.forEach(function(t) { if (t.from != null && vol >= t.from && (t.to == null || vol <= t.to)) mT = t; });
          if (mT) {
            adj = rnd(mT.amount);
            adj_formula = basisLbl + ' excess=' + fmt(excess) + ' → ARC tier amount ' + fmt(mT.amount) + ' = +' + fmt(adj);
          } else {
            adj_formula = 'ARC: no matching tier for vol=' + fmt(vol);
          }
        }

      } else if (zone === 'RRC') {
        var deficit = rnd(rrcStart - vol);
        var basisLblR = useBLVol ? 'BL(' + fmt(baseline) + ')−Vol' : 'vLo(' + fmt(vlo) + ')−Vol';

        if (dbType === 'Flat') {
          /* RRC Unit Rate is a reduction off the plain Rate, not the credit
             rate itself -- same logic as ARC. */
          var effRrcRate = (line.rate || 0) - (line.rrcRate || 0);
          adj = -rnd(deficit * effRrcRate);
          adj_formula = '(' + (useBLVol ? 'Baseline(' + fmt(baseline) + ')' : 'vLo(' + fmt(vlo) + ')') + ' − ' + fmt(vol) + ') × (Rate(' + fmt(line.rate) + ') − RRC_Unit_Rate(' + fmt(line.rrcRate) + ')=' + fmt(effRrcRate) + ') = ' + fmt(adj);

        } else if (dbType === 'Tier Based') {
          /* Each tier covers its own absolute volume band — only the units of
             `vol`'s shortfall that fall inside that band are credited at its rate. */
          var rrcTiers = derivedTiers.filter(function(t) { return (t.direction || '').toUpperCase() === 'RRC'; });
          var rparts = [];
          rrcTiers.forEach(function(t) {
            if (t.from == null) return;
            var effTo = t.to != null ? t.to : rrcStart;
            var u = Math.min(effTo, rrcStart) - Math.max(vol, t.from - 1);
            if (u > 0) { adj -= rnd(u * t.unitRate); rparts.push(fmt(u) + ' @ ' + fmt(t.unitRate) + ' = −' + fmt(rnd(u * t.unitRate))); }
          });
          adj_formula = basisLblR + ' deficit=' + fmt(deficit) + ' → ' + (rparts.join(' + ') || '0');

        } else if (dbType === 'Tier Range Based') {
          /* Bulk: all deficit units at the rate of whichever tier vol falls in */
          var rrcTiersR = derivedTiers.filter(function(t) { return (t.direction || '').toUpperCase() === 'RRC'; });
          var mR = null;
          rrcTiersR.forEach(function(t) { if (t.from != null && vol >= t.from && (t.to == null || vol <= t.to)) mR = t; });
          if (mR) {
            adj = -rnd(mR.amount);
            adj_formula = basisLblR + ' deficit=' + fmt(deficit) + ' → RRC tier amount ' + fmt(mR.amount) + ' = ' + fmt(adj);
          } else {
            adj_formula = 'RRC: no matching tier for vol=' + fmt(vol);
          }
        }

      } else {
        adj_formula = 'Within Band [' + fmt(vlo) + '–' + fmt(vup) + '] → 0';
      }

      adj   = rnd(adj);
      total = rnd(base + adj);
    } else if (rateType !== 'Slab Incremental' && rateType !== 'Slab Bulk') {
      total = rnd(base); // no deadband for these types
    }

    var finalTotal  = (mbgAmt !== null && total < mbgAmt) ? mbgAmt : total;
    var mbg_formula = (mbgAmt !== null && finalTotal !== total)
      ? 'MBG floor(' + fmt(mbgAmt) + ') → raised from ' + fmt(total) : '';

    var final_calc;
    if (adj === 0) {
      final_calc = finalTotal !== total ? fmt(total) + ' → MBG(' + fmt(finalTotal) + ')' : fmt(finalTotal);
    } else if (adj > 0) {
      final_calc = fmt(base) + ' + ' + fmt(adj) + ' = ' + fmt(total) + (finalTotal !== total ? ' → MBG(' + fmt(finalTotal) + ')' : '');
    } else {
      final_calc = fmt(base) + ' − ' + fmt(Math.abs(adj)) + ' = ' + fmt(total) + (finalTotal !== total ? ' → MBG(' + fmt(finalTotal) + ')' : '');
    }

    return {
      vol: vol, vup: vup, vlo: vlo, zone: zone,
      base: base, adj: adj, total: total,
      finalTotal: finalTotal, mbgLifted: finalTotal !== total,
      base_formula: base_formula, adj_formula: adj_formula,
      mbg_formula: mbg_formula, final_calc: final_calc
    };
  }

  class loadCalcBreakdownChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;
      $page.variables.isFetching = true;

      try {
        /* ── 1. Estimation header ─────────────────────────────────────── */
        var est = {};
        try {
          var estResp = await Actions.callRest(context, { endpoint: 'oc_estimation/getEstimationById', uriParams: { id: estimationId } });
          if (estResp.ok) {
            var rb = estResp.body;
            if (typeof rb === 'string') { try { rb = JSON.parse(rb); } catch (e) { rb = {}; } }
            est = rb || {};
          }
        } catch (e) { console.warn('[calcBreakdown] header fetch failed:', e && e.message); }

        var startRaw    = est.startDate    || est.start_date    || $page.variables.startDate    || '';
        var endRaw      = est.endDate      || est.end_date      || $page.variables.endDate      || '';
        var transRaw    = est.transitionEndDate || est.transition_end_date || $page.variables.transEndDate || '';
        var currencyCode = est.currencyCode || est.currency_code || $page.variables.currencyCode || 'INR';
        var rcIdFromEst  = est.rateCardId  || est.rate_card_id  || null;

        $page.variables.currencyCode     = currencyCode;
        $page.variables.estimationNumber = est.estimationNumber || est.estimation_number || $page.variables.estimationNumber || '';
        $page.variables.estimationStatus = est.status           || $page.variables.estimationStatus || '';

        var months = buildProjectMonths(startRaw, endRaw);

        /* ── 2. Trigger PNL save + load PNL rows ─────────────────────── */
        var laborRevTotal = 0, volRevTotal = 0, grossRevTotal = 0, totalCostTotal = 0, grossMarginTotal = 0, otherRevTotal = 0, discountTotal = 0;
        var pnlRows = [];
        try {
          await fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/save', {
            method: 'POST', credentials: 'include',
            headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
            body: JSON.stringify({ actor: 'VBCS', comments: '' })
          });
        } catch (e) { console.warn('[calcBreakdown] save non-fatal:', e && e.message); }

        try {
          var pnlResp = await fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/pnl', { credentials: 'include', headers: { 'Accept': 'application/json' } });
          if (pnlResp.ok) {
            var pnlJson = await pnlResp.json();
            pnlRows = Array.isArray(pnlJson.items) ? pnlJson.items : [];
            pnlRows.forEach(function(r) {
              laborRevTotal    += num(r.labor_revenue);
              volRevTotal      += num(r.volume_revenue);
              grossRevTotal    += num(r.gross_revenue);
              totalCostTotal   += num(r.total_cost);
              grossMarginTotal += num(r.gross_margin);
              otherRevTotal    += num(r.other_revenue) || 0;
              discountTotal    += num(r.discount) || 0;
            });
          }
        } catch (e) { console.warn('[calcBreakdown] pnl fetch failed:', e && e.message); }

        var labR  = rnd(laborRevTotal);
        var volR  = rnd(volRevTotal);
        var othR  = rnd(otherRevTotal || (grossRevTotal - laborRevTotal - volRevTotal));
        var discR = rnd(discountTotal);
        var grR   = rnd(grossRevTotal);
        var tcR   = rnd(totalCostTotal);
        var gmR   = rnd(grossMarginTotal);
        var gmpct = grR !== 0 ? rnd(gmR / grR * 100) : 0;

        /* Build formula strings for each KPI */
        var grParts = [fmt(labR) + ' (labor)'];
        if (volR) grParts.push(fmt(volR) + ' (volume)');
        if (othR) grParts.push(fmt(othR) + ' (other)');
        if (discR) grParts.push('−' + fmt(Math.abs(discR)) + ' (discount)');
        var grFormula = grParts.join(' + ') + ' = ' + fmt(grR);

        var gmFormula = '(' + fmt(grR) + ' − ' + fmt(tcR) + ') ÷ ' + fmt(grR) + ' × 100 = ' + gmpct.toFixed(2) + '%';

        $page.variables.summaryKpis = {
          laborRevenue:    labR,
          volumeRevenue:   volR,
          otherRevenue:    othR,
          grossRevenue:    grR,
          totalCost:       tcR,
          grossMargin:     gmR,
          grossMarginPct:  gmpct,
          laborRevFormula:  'Sum of monthly (billed hrs × bill rate) per resource',
          volumeRevFormula: 'Sum of monthly billing per rate card line',
          grossRevFormula:  grFormula,
          totalCostFormula: 'Resource cost + Direct costs + Overhead allocations',
          grossMarginFormula: gmFormula
        };

        /* ── 2b. P&L Reconciliation Table ────────────────────────────── */
        /* Row definitions matching Financial Summary line items in order  */
        var PNL_DEFS = [
          { id: 'hdr_rev',   label: 'REVENUE',                     field: null,                    type: 'header'   },
          { id: 'labor_rev', label: 'Labor Revenue',                field: 'labor_revenue',         type: 'normal',  note: 'Billed hrs × bill rate per resource (see Section 1)' },
          { id: 'vol_rev',   label: 'Volume Revenue',               field: 'volume_revenue',        type: 'normal',  note: 'Rate card billing per line per month (see Section 4)' },
          { id: 'other_rev', label: 'Other Revenue',                field: '_other_revenue',        type: 'normal',  note: 'OCR Revenue-type lines (see Section 2)' },
          { id: 'gross_rev', label: 'GROSS REVENUE',                field: 'gross_revenue',         type: 'total',   note: 'Labor + Volume + Other Revenue' },
          { id: 'discount',  label: 'Discount',                     field: 'discount',              type: 'normal'   },
          { id: 'net_rev',   label: 'NET REVENUE',                  field: 'net_revenue',           type: 'total'    },
          { id: 'hdr_dc',    label: 'DIRECT COSTS',                 field: null,                    type: 'header'   },
          { id: 'res_cost',  label: 'Resource Costs',               field: 'resource_cost',         type: 'normal',  note: 'Corp rate × billed hours per resource' },
          { id: 'od_lab',    label: 'Other Direct Labor',           field: 'other_direct_labor',    type: 'normal',  note: 'Other Cost & Revenue lines (Labor)' },
          { id: 'od_nlab',   label: 'Other Direct Non-Labor',       field: 'other_direct_non_labor',type: 'normal',  note: 'Other Cost & Revenue lines (Non-Labor)' },
          { id: 'tdc',       label: 'TOTAL DIRECT COSTS',           field: 'total_direct_cost',     type: 'subtotal' },
          { id: 'dgm',       label: 'DIRECT GROSS MARGIN',          field: 'direct_gm',             type: 'subtotal' },
          { id: 'hdr_oh',    label: 'OVERHEAD & ADJUSTMENTS',       field: null,                    type: 'header'   },
          { id: 'travel',    label: 'Travel',                       field: 'travel_cost',           type: 'normal',  note: 'Travel % (GI) × Net Revenue' },
          { id: 'cont',      label: 'Contingency',                  field: 'contingency_cost',      type: 'normal',  note: 'Contingency % (GI) × Net Revenue' },
          { id: 'comm',      label: 'Commission',                   field: 'commission_cost',       type: 'normal',  note: 'Commissions % (GI) × Net Revenue' },
          { id: 'innov',     label: 'Innovation Fund',              field: 'innovation_cost',       type: 'normal',  note: 'Innovation Fund % (GI) × Net Revenue' },
          { id: 'mgmt',      label: 'Mgmt Overhead',                field: 'mgmt_overhead',         type: 'normal',  note: 'Mgmt Overheads % (GI) × Net Revenue' },
          { id: 'gm',        label: 'GROSS MARGIN',                 field: 'gross_margin',          type: 'total'    },
          { id: 'hdr_sga',   label: 'SGA & TOTAL',                  field: null,                    type: 'header'   },
          { id: 'sga',       label: 'SGA Costs',                    field: 'sga_cost',              type: 'normal',  note: 'SGA % (GI) × Net Revenue' },
          { id: 'tc',        label: 'TOTAL COSTS',                  field: 'total_cost',            type: 'total'    },
          { id: 'om',        label: 'OPERATING MARGIN',             field: 'operating_margin',      type: 'total'    }
        ];

        /* Index PNL rows by YYYY-MM key; inject computed _other_revenue per row */
        var pnlByMk = {};
        pnlRows.forEach(function(r) {
          /* Other Revenue = Gross Revenue minus Labor and Volume (OCR revenue-type lines) */
          r._other_revenue = rnd(num(r.gross_revenue) - num(r.labor_revenue) - num(r.volume_revenue));
          pnlByMk[r.period_year + '-' + pad2(r.period_month)] = r;
        });

        /* Build dynamic columns: fixed label col + one per project month + TOTAL */
        var pnlCols = [
          { headerText: 'P&L Line Item', field: 'row_label', width: '230px', frozenEdge: 'start' },
          { headerText: 'Source',        field: 'row_note',  width: '240px' }
        ];
        months.forEach(function(m) { pnlCols.push({ headerText: m.label, field: 'mk_' + m.key.replace('-','_'), width: '110px' }); });
        pnlCols.push({ headerText: 'TOTAL', field: 'pnl_total', width: '130px' });

        var pnlTableRows = PNL_DEFS.map(function(def) {
          var row = { row_id: def.id, row_label: (def.type === 'header' ? '── ' + def.label + ' ──' : (def.type === 'total' ? '= ' + def.label : (def.type === 'subtotal' ? '= ' + def.label : '    ' + def.label))), row_note: def.note || '' };
          if (!def.field) {
            months.forEach(function(m) { row['mk_' + m.key.replace('-','_')] = ''; });
            row.pnl_total = '';
          } else {
            var total = 0;
            months.forEach(function(m) {
              var r = pnlByMk[m.key];
              var val = r ? rnd(num(r[def.field])) : 0;
              row['mk_' + m.key.replace('-','_')] = val !== 0 ? val : 0;
              total += val;
            });
            row.pnl_total = rnd(total);
          }
          return row;
        });

        $page.variables.pnlTableColumns = pnlCols;
        $page.variables.pnlTableADP.data = pnlTableRows;

        /* ── 3. Resource Loading ──────────────────────────────────────── */
        try {
          /* Cache-busted native fetch (like the RLS page): Actions.callRest is served
             from VBCS offline-persistence cache, so just-added/removed resources were
             missing here until the cache expired. ?nocache= forces a fresh read. */
          var rlsResp = await fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/rls?nocache=' + Date.now(),
            { credentials: 'include', headers: { 'Accept': 'application/json' } });
          if (rlsResp.ok) {
            var rlsBody  = await rlsResp.json();
            var rlsItems = Array.isArray(rlsBody.items) ? rlsBody.items : (Array.isArray(rlsBody) ? rlsBody : []);

            /* Build month cols spanning the resource date range */
            var rlsMinStart = null, rlsMaxEnd = null;
            rlsItems.forEach(function(item) {
              if (item.eff_start_date) { var d = new Date(item.eff_start_date); if (!rlsMinStart || d < rlsMinStart) rlsMinStart = d; }
              if (item.eff_end_date)   { var d2 = new Date(item.eff_end_date);  if (!rlsMaxEnd  || d2 > rlsMaxEnd)   rlsMaxEnd  = d2; }
            });

            var rlsMonthCols = [];
            if (rlsMinStart && rlsMaxEnd) {
              var cy = rlsMinStart.getFullYear(), cm = rlsMinStart.getMonth() + 1;
              var ey = rlsMaxEnd.getFullYear(),   em = rlsMaxEnd.getMonth() + 1;
              while (cy < ey || (cy === ey && cm <= em)) {
                var lbl = MONTH_NAMES[cm] + ' ' + String(cy).slice(2);
                rlsMonthCols.push({ label: lbl, field: 'hc_' + cy + '_' + pad2(cm), year: cy, month: cm });
                cm++; if (cm > 12) { cm = 1; cy++; }
              }
            }

            var rlsCols = [
              { headerText: 'Role',         field: 'role_name',    width: '180px', frozenEdge: 'start' },
              { headerText: 'Country',      field: 'country',      width: '110px' },
              { headerText: 'Type',         field: 'res_type',     width: '110px' },
              { headerText: 'Billable Status', field: 'billing_status', width: '110px' },
              { headerText: 'Alloc %',      field: 'alloc_pct',    width: '80px'  },
              { headerText: 'Corp Rate/hr', field: 'corp_rate',    width: '110px' },
              { headerText: 'Bill Rate/hr', field: 'bill_rate',    width: '110px' }
            ];
            rlsMonthCols.forEach(function(m) { rlsCols.push({ headerText: m.label, field: m.field, width: '80px' }); });

            var rlsRows = rlsItems.map(function(item) {
              var iStart = item.eff_start_date ? new Date(item.eff_start_date) : null;
              var iEnd   = item.eff_end_date   ? new Date(item.eff_end_date)   : null;
              var rc     = item.resource_count  || 1;
              var alloc  = (item.allocation_pct || 100) / 100;
              var row = {
                role_name:      item.role_name || ('Line ' + item.line_no),
                country:        item.country_name || '—',
                res_type:       item.resource_type || '—',
                billing_status: item.billing_status || '—',
                alloc_pct:      (item.allocation_pct != null ? item.allocation_pct : 100) + '%',
                corp_rate: num(item.corp_rate_per_hr).toFixed(2),
                bill_rate: num(item.bill_rate_per_hr).toFixed(2)
              };
              rlsMonthCols.forEach(function(m) {
                if (!iStart || !iEnd) { row[m.field] = ''; return; }
                var mS = new Date(m.year, m.month - 1, 1);
                var mE = new Date(m.year, m.month, 0);
                if (iEnd < mS || iStart > mE) { row[m.field] = ''; return; }
                var oS = iStart > mS ? iStart : mS;
                var oE = iEnd   < mE ? iEnd   : mE;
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
        } catch (e) { console.warn('[calcBreakdown] RLS fetch failed:', e && e.message); }

        /* ── 4. Other Cost & Revenue ──────────────────────────────────── */
        try {
          var ocrResp = await Actions.callRest(context, { endpoint: 'oc_estimation/getOtherCosts', uriParams: { id: estimationId } });
          if (ocrResp.ok) {
            var ocrBody  = ocrResp.body || {};
            if (typeof ocrBody === 'string') { try { ocrBody = JSON.parse(ocrBody); } catch(e) { ocrBody = {}; } }
            var ocrItems = Array.isArray(ocrBody.items) ? ocrBody.items : (Array.isArray(ocrBody) ? ocrBody : []);

            var ocrCols = [
              { headerText: 'Category',    field: 'category',    width: '110px', frozenEdge: 'start' },
              { headerText: 'Type',        field: 'cost_type',   width: '140px' },
              { headerText: 'Vendor',      field: 'vendor_name', width: '140px' },
              { headerText: 'Description', field: 'description', width: '200px' }
            ];
            months.forEach(function(m) { ocrCols.push({ headerText: m.label, field: 'amt_' + m.key.replace('-', '_'), width: '110px' }); });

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
        } catch (e) { console.warn('[calcBreakdown] OCR fetch failed:', e && e.message); }

        /* ── 5. General Inputs (by year) ─────────────────────────────── */
        try {
          /* Compute year slots (same as computeYearSlotsChain) */
          var start = parseDate(startRaw), end2 = parseDate(endRaw), trans = transRaw ? parseDate(transRaw) : null;
          var totalMonths = start && end2 ? (end2.year - start.year) * 12 + (end2.month - start.month) : 0;
          var transMonths = (trans && start && trans.year >= start.year)
            ? (trans.year - start.year) * 12 + (trans.month - start.month) : 0;
          var normalMonths = totalMonths - transMonths;
          $page.variables.gi_hasYear0  = transMonths > 0;
          $page.variables.gi_yearCount = Math.min(5, Math.max(1, Math.ceil(Math.max(1, normalMonths) / 12)));

          var giResp = await Actions.callRest(context, { endpoint: 'oc_estimation/getGeneralInputs', uriParams: { id: estimationId } });
          if (giResp.ok) {
            var giBody = giResp.body || {};
            var giRows = Array.isArray(giBody.items) ? giBody.items : (Array.isArray(giBody) ? giBody : []);
            giRows.sort(function(a, b) { return (a.year_index || 0) - (b.year_index || 0); });

            if (giRows.length > 0) {
              var COL_MAP = {
                travel: 'travel_pct', contingency: 'contingency_pct', commissions: 'commissions_pct',
                innovFund: 'innovation_fund_pct', mgmtOverheads: 'mgmt_overheads_pct', sgaCosts: 'sga_costs_pct',
                annualRateDiscount: 'annual_rate_discount_pct', contractorCOLA: 'contractor_cola_pct'
              };
              var gi_vals = {};
              Object.keys(COL_MAP).forEach(function(f) {
                gi_vals[f] = giRows.map(function(r) { return Number(r[COL_MAP[f]]) || 0; }).concat([0,0,0,0,0,0]).slice(0, 6);
              });
              $page.variables.gi_values = gi_vals;
            }
          }
        } catch (e) { console.warn('[calcBreakdown] GI fetch failed:', e && e.message); }

        /* ── 6. Volume Revenue (deadband detail) ─────────────────────── */
        if (months.length > 0) {
          try {
            /* Resolve rate card */
            var resolvedRcId = rcIdFromEst;
            if (!resolvedRcId) {
              var listResp = await Actions.callRest(context, {
                endpoint: 'oc_ratecard/listRateCards', uriParams: {},
                parameters: { client_name: est.clientName || est.client_name || '' }
              });
              if (listResp.ok) {
                var lb = listResp.body;
                if (typeof lb === 'string') { try { lb = JSON.parse(lb); } catch(e) { lb = {}; } }
                var allRc = Array.isArray(lb.items) ? lb.items : (Array.isArray(lb) ? lb : []);
                var oppL = (est.opportunityName || est.opportunity_name || '').toLowerCase();
                var clientL = (est.clientName || est.client_name || '').toLowerCase();
                var byOpp = oppL ? allRc.filter(function(rc) {
                  return (rc.client_name||'').toLowerCase() === clientL && (rc.opportunity_name||'').toLowerCase() === oppL;
                }) : [];
                var matched = byOpp.length ? byOpp[0]
                  : allRc.filter(function(rc) { return rc.status === 'Approved' && (rc.client_name||'').toLowerCase() === clientL; })[0]
                  || (allRc.length ? allRc[0] : null);
                if (matched) resolvedRcId = matched.rate_card_id;
              }
            }

            var cfgLines = [];
            if (resolvedRcId) {
              var rcResp = await Actions.callRest(context, { endpoint: 'oc_ratecard/getRateCardById', uriParams: { id: resolvedRcId } });
              if (rcResp.ok) {
                var rcb = rcResp.body;
                if (typeof rcb === 'string') { try { rcb = JSON.parse(rcb); } catch(e) { rcb = {}; } }
                cfgLines = (Array.isArray(rcb.lines) ? rcb.lines : []).filter(function(ln) { return ln.itemName; });
              }
            }

            /* Load saved volumes */
            var saved = {};
            var volMResp = await Actions.callRest(context, { endpoint: 'oc_estimation/getAllVolMonthly', uriParams: { id: estimationId } });
            if (volMResp.ok) {
              var vmb = volMResp.body;
              if (typeof vmb === 'string') { try { vmb = JSON.parse(vmb); } catch(e) { vmb = {}; } }
              (Array.isArray(vmb.items) ? vmb.items : []).forEach(function(row) {
                var rcId = row.rate_card_line_id;
                if (!rcId) return;
                if (!saved[rcId]) saved[rcId] = {};
                saved[rcId][row.period_year + '-' + pad2(row.period_month)] = num(row.est_volume);
              });
            }

            /* Build params table rows (one per rate card line) */
            var volParamRows = cfgLines.map(function(ln, i) {
              var lineId = ln.lineId != null ? ln.lineId : (ln.lineNo != null ? ln.lineNo : (i + 1));
              var rt = ln.rateType || 'Flat';
              var isSlabType = rt === 'Slab Incremental' || rt === 'Slab Bulk';
              var rateDisplay = isSlabType
                ? (ln.slabs || []).map(function(s) {
                    var fr = s.volumeFrom != null ? fmt(Number(s.volumeFrom)) : '1';
                    var to = s.volumeTo   != null ? fmt(Number(s.volumeTo))   : '∞';
                    return fr + '–' + to + ' @ ' + fmt(num(s.slabRate));
                  }).join(' | ') || '—'
                : num(ln.rate).toFixed(4);
              return {
                vp_key:          String(lineId),
                item_name:       ln.itemName || '—',
                unit_name:       ln.unitName || '—',
                rate_type:       rt,
                rate:            rateDisplay,
                baseline:        num(ln.baselineVolume),
                up_pct:          num(ln.upsidePct),
                dn_pct:          num(ln.downsidePct),
                arc_rate:        num(ln.arcUnitRate),
                rrc_rate:        num(ln.rrcUnitRate),
                rev_calc_from:   ln.revenueCalcFrom || 'Entered Volume',
                deadband_type:   ln.deadbandApplicable === 'Yes' ? (ln.deadbandType || 'Flat') : 'None',
                mbg:             ln.mbgApplicable === 'Yes' ? (num(ln.mbgAmount) || '—') : '—',
                formula:         buildFormulaStr(ln)
              };
            });

            /* Build monthly detail rows (one per line × month) + per-item subtotals */
            var volDetailRows = [];
            var grandTotalRev = 0;
            cfgLines.forEach(function(ln, i) {
              var lineId   = ln.lineId != null ? ln.lineId : (ln.lineNo != null ? ln.lineNo : (i + 1));
              var lineObj  = {
                rateType:           ln.rateType || 'Flat',
                rate:               num(ln.rate),
                fixedAmount:        num(ln.fixedAmount),
                baseline:           num(ln.baselineVolume),
                upPct:              num(ln.upsidePct),
                dnPct:              num(ln.downsidePct),
                arcRate:            num(ln.arcUnitRate),
                rrcRate:            num(ln.rrcUnitRate),
                deadbandApplicable: ln.deadbandApplicable || 'No',
                deadbandType:       ln.deadbandType || 'Flat',
                deadbandCalcBasis:  ln.deadbandCalcBasis || ln.deadband_calc_basis || ln.deadBandCalcBasis || 'From Deadband volume',
                revenueCalcFrom:    ln.revenueCalcFrom || 'Entered Volume',
                mbgApplicable:      ln.mbgApplicable || 'No',
                mbg:                num(ln.mbgAmount),
                slabs:              (ln.slabs || []).map(function(s) { return { from: num(s.volumeFrom), to: s.volumeTo != null ? Number(s.volumeTo) : null, rate: num(s.slabRate) }; }),
                tiers:              (ln.tiers || []).map(function(t) { return { direction: t.direction, tierNo: t.tierNo != null ? Number(t.tierNo) : null, from: t.volumeFrom != null ? Number(t.volumeFrom) : null, to: t.volumeTo != null ? Number(t.volumeTo) : null, unitRate: num(t.tierUnitRate), amount: num(t.tierAmount), pct: t.unitRateChangePct != null ? Number(t.unitRateChangePct) : null }; })
              };
              var savedLine = saved[lineId] || {};
              var itemTotal = 0;
              months.forEach(function(m) {
                var vol = savedLine[m.key] != null ? savedLine[m.key] : null;
                var d   = computeVolDetail(lineObj, vol);
                if (vol != null) itemTotal += d.finalTotal;
                volDetailRows.push({
                  vd_key:       lineId + '_' + m.key,
                  item_name:    ln.itemName || '—',
                  month_lbl:    m.label,
                  vol:          vol != null ? vol : '—',
                  vup:          d.vup != null ? d.vup : '—',
                  vlo:          d.vlo != null ? d.vlo : '—',
                  zone:         d.zone,
                  base_formula: vol != null ? d.base_formula : '—',
                  base_rev:     vol != null ? d.base : '—',
                  adj_formula:  vol != null ? d.adj_formula  : '—',
                  adj:          vol != null ? d.adj          : '—',
                  final_calc:   vol != null ? d.final_calc   : '—',
                  total_rev:    vol != null ? d.finalTotal   : '—',
                  mbg_formula:  vol != null ? d.mbg_formula  : '',
                  mbg_flag:     d.mbgLifted ? 'MBG' : ''
                });
              });
              /* Per-item subtotal row */
              var itemTotalR = rnd(itemTotal);
              grandTotalRev += itemTotalR;
              volDetailRows.push({
                vd_key:      lineId + '_SUBTOTAL',
                item_name:   (ln.itemName || '—') + ' — SUBTOTAL',
                month_lbl:   months.length + ' months',
                vol: '—', vup: '—', vlo: '—', zone: '—',
                base_formula: '—', base_rev: '—', adj_formula: '—', adj: '—',
                final_calc:  '∑ ' + months.length + ' months',
                total_rev:   itemTotalR,
                mbg_formula: '', mbg_flag: ''
              });
            });
            /* Grand total row */
            volDetailRows.push({
              vd_key:      'VOL_GRAND_TOTAL',
              item_name:   '= VOLUME REVENUE TOTAL',
              month_lbl:   '', vol: '', vup: '', vlo: '', zone: '',
              base_formula: '', base_rev: '', adj_formula: '', adj: '',
              final_calc:  '∑ all lines',
              total_rev:   rnd(grandTotalRev),
              mbg_formula: '', mbg_flag: ''
            });

            $page.variables.volParamsADP.data   = volParamRows;
            $page.variables.volDetailADP.data   = volDetailRows;

          } catch (e) { console.warn('[calcBreakdown] Volume fetch failed:', e && e.message); }
        }

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Load Error',
          message: (err && err.message) || 'Failed to load Calculation Breakdown.',
          type: 'error', displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadCalcBreakdownChain;
});
