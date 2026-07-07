/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadAdditionalInfoChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      /* COLA country dropdown = the countries entered in THIS rate card's Labour Rates
         (distinct oc_rc_labor_line.country). Sources, in order of reliability:
           1. rcDetailDraft.labourRatesData in sessionStorage — the EXACT rows the detail
              page just displayed (set by navigateToAdditionalInfoChain before navigating).
              Env-independent: it is whatever the user sees under "Labour Rates".
           2. Raw fetch of the labour lines. The detail page reads these from the hardcoded
              o2c_uat ORDS base and does so reliably, so match that base here rather than
              $application.variables.ordsBaseUrl — the deploy patch repoints ordsBaseUrl per
              env (UAT->dev), which can point at a schema where this card has no lines and
              leaves the dropdown empty ("No matches found") even though Labour Rates shows
              countries. See navigateToAdditionalInfoChain / loadDetailPageChain.
           3. All active countries — only when the card has no labour lines yet.
         getLabourLines / lovActiveCountries are unreliable via Actions.callRest here
         (not in the design-time catalog / silent failures), hence raw fetch. */
      try {
        var names = [], seen = {};
        var rcIdForCtry = $page.variables.rateCardId;

        // 1) Countries from the on-screen Labour Rates the detail page handed off.
        try {
          var draftRaw = sessionStorage.getItem('rcDetailDraft');
          if (draftRaw) {
            var draftObj = JSON.parse(draftRaw);
            var draftMatches = !rcIdForCtry || !draftObj.rateCardId
                               || String(draftObj.rateCardId) === String(rcIdForCtry);
            if (draftMatches && Array.isArray(draftObj.labourRatesData)) {
              draftObj.labourRatesData.forEach(function (l) {
                var c = (l && typeof l.country === 'string') ? l.country.trim() : '';
                if (c && !seen[c]) { seen[c] = true; names.push(c); }
              });
            }
          }
        } catch (dErr) { /* fall through to fetch */ }

        // 2) Fetch labour lines from the same ORDS base the detail page reads reliably.
        var ordsBase = 'https://ords-sit.rite.digital/ords/o2c_uat';
        if (!names.length && rcIdForCtry) {
          try {
            var labourResp = await fetch(
              ordsBase + '/oc/ratecards/' + rcIdForCtry + '/labor-lines?nocache=' + Date.now(),
              { credentials: 'include', headers: { 'Accept': 'application/json' } }
            );
            if (labourResp.ok) {
              var labourBody = await labourResp.json();
              ((labourBody && labourBody.items) || []).forEach(function (l) {
                var c = (l && typeof l.country === 'string') ? l.country.trim() : '';
                if (c && !seen[c]) { seen[c] = true; names.push(c); }
              });
            }
          } catch (llErr) { /* fall back below */ }
        }
        if (!names.length) {
          try {
            var acResp = await fetch(
              ordsBase + '/oc/lov/active-countries?nocache=' + Date.now(),
              { credentials: 'include', headers: { 'Accept': 'application/json' } }
            );
            if (acResp.ok) {
              var acBody = await acResp.json();
              ((acBody && acBody.items) || []).forEach(function (c) {
                var n = c && c.country_name;
                if (n && !seen[n]) { seen[n] = true; names.push(n); }
              });
            }
          } catch (acErr) { /* no-op */ }
        }
        $page.variables.colaCountryList = names.map(function (n) { return { value: n, label: n }; });
        try { console.log('[COLA] rcId=' + rcIdForCtry + ' countries=' + JSON.stringify(names) + ' listLen=' + (($page.variables.colaCountryList || []).length)); } catch (lg) {}
      } catch (e) { try { console.log('[COLA] country-load ERROR:', (e && e.message) || e); } catch (lg) {} }

      /* Group per-country COLA rows (the DB stores one row per country) into one editable
         entry per (%, dates, description), each carrying a countries[] array for the
         multi-select. Idempotent — an entry already holding countries[] folds in cleanly. */
      function groupColaEntries(entries) {
        var byKey = {}, order = [], out = [], no = 1;
        (entries || []).forEach(function (e) {
          var ctys = [];
          if (Array.isArray(e.countries))    ctys = e.countries.slice();
          else if (Array.isArray(e.country))  ctys = e.country.slice();
          else if (typeof e.country === 'string' && e.country.trim()) ctys = [e.country.trim()];
          var pct  = (e.colaPercent !== undefined && e.colaPercent !== null) ? e.colaPercent : null;
          var desc = e.description || '';
          var from = e.fromDate || '';
          var to   = e.toDate   || '';
          var key  = [pct, desc, from, to].join('||');
          if (!byKey[key]) {
            byKey[key] = { entryNo: no++, countries: [], colaPercent: pct, description: desc, fromDate: from, toDate: to };
            order.push(key);
          }
          ctys.forEach(function (c) {
            c = (typeof c === 'string') ? c.trim() : c;
            if (c && byKey[key].countries.indexOf(c) < 0) byKey[key].countries.push(c);
          });
        });
        order.forEach(function (k) { out.push(byKey[k]); });
        return out;
      }

      var rcId = $page.variables.rateCardId;
      if (!rcId) {
        var pending = window._pendingAdditionalInfo;
        if (pending) {
          // Wrap in try-catch: pending values may be VB reactive proxies if deep-copy failed
          try {
            $page.variables.flatDiscountOnsite     = pending.flatDiscountOnsite     !== undefined ? pending.flatDiscountOnsite     : null;
            $page.variables.flatDiscountOffshore   = pending.flatDiscountOffshore   !== undefined ? pending.flatDiscountOffshore   : null;
            $page.variables.volDiscountType        = pending.volDiscountType        || 'Flat Rate';
            $page.variables.volFlatDiscount        = pending.volFlatDiscount        !== undefined ? pending.volFlatDiscount        : null;
            $page.variables.cappedHoursOnsite      = pending.cappedHoursOnsite      !== undefined ? pending.cappedHoursOnsite      : null;
            $page.variables.cappedHoursOffshore    = pending.cappedHoursOffshore    !== undefined ? pending.cappedHoursOffshore    : null;
            $page.variables.billingCapPeriod       = pending.billingCapPeriod       || 'Month';
            $page.variables.billingCapDayAmt       = pending.billingCapDayAmt       !== undefined ? pending.billingCapDayAmt       : null;
            $page.variables.billingCapWeekAmt      = pending.billingCapWeekAmt      !== undefined ? pending.billingCapWeekAmt      : null;
            $page.variables.billingCapFortnightAmt = pending.billingCapFortnightAmt !== undefined ? pending.billingCapFortnightAmt : null;
            $page.variables.billingCapMonthAmt     = pending.billingCapMonthAmt     !== undefined ? pending.billingCapMonthAmt     : null;
            $page.variables.billingCapYearAmt      = pending.billingCapYearAmt      !== undefined ? pending.billingCapYearAmt      : null;
            $page.variables.volDiscountApplicable  = pending.volDiscountApplicable  || 'No';
            $page.variables.discountFrequency      = pending.discountFrequency      || 'Quarterly';
            $page.variables.overtimeApplicable     = pending.overtimeApplicable     || 'No';
            $page.variables.shiftApplicable        = pending.shiftApplicable        || 'No';
            $page.variables.leaveLossCoverage      = pending.leaveLossCoverage      || 'No';
            if (pending.volSlabEntries && pending.volSlabEntries.length > 0) {
              $page.variables.volSlabEntries = pending.volSlabEntries;
            }
            if (pending.colaEntries && pending.colaEntries.length > 0) {
              var grpPending = groupColaEntries(pending.colaEntries);
              $page.variables.colaEntries = grpPending;
              $page.variables.colaEntriesADP.data = grpPending;
            }
          } catch(e) {
            console.warn('[loadAdditionalInfoChain] Error restoring pending data:', e.message);
          }
        }
        return;
      }

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/getAdditionalInfo',
          uriParams: { id: rcId }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var d = response.body;
        if (typeof d === 'string') {
          try { d = JSON.parse(d); } catch(e) { d = {}; }
        }
        d = d || {};

        $page.variables.flatDiscountOnsite     = d.flatDiscountOnsite     !== undefined ? d.flatDiscountOnsite     : null;
        $page.variables.flatDiscountOffshore   = d.flatDiscountOffshore   !== undefined ? d.flatDiscountOffshore   : null;
        $page.variables.volDiscountType        = d.volDiscountType        || 'Flat Rate';
        $page.variables.volFlatDiscount        = d.volFlatDiscount        !== undefined ? d.volFlatDiscount        : null;
        $page.variables.cappedHoursOnsite      = d.cappedHoursOnsite      !== undefined ? d.cappedHoursOnsite      : null;
        $page.variables.cappedHoursOffshore    = d.cappedHoursOffshore    !== undefined ? d.cappedHoursOffshore    : null;
        $page.variables.billingCapPeriod       = d.billingCapPeriod       || 'Month';
        $page.variables.billingCapDayAmt       = d.billingCapDayAmt       !== undefined ? d.billingCapDayAmt       : null;
        $page.variables.billingCapWeekAmt      = d.billingCapWeekAmt      !== undefined ? d.billingCapWeekAmt      : null;
        $page.variables.billingCapFortnightAmt = d.billingCapFortnightAmt !== undefined ? d.billingCapFortnightAmt : null;
        $page.variables.billingCapMonthAmt     = d.billingCapMonthAmt     !== undefined ? d.billingCapMonthAmt     : null;
        $page.variables.billingCapYearAmt      = d.billingCapYearAmt      !== undefined ? d.billingCapYearAmt      : null;
        $page.variables.volDiscountApplicable  = d.volDiscountApplicable  || 'No';
        $page.variables.discountFrequency      = d.discountFrequency      || 'Quarterly';
        $page.variables.overtimeApplicable     = d.overtimeApplicable     || 'No';
        $page.variables.shiftApplicable        = d.shiftApplicable        || 'No';
        $page.variables.leaveLossCoverage      = d.leaveLossCoverage      || 'No';

        // Arrays: use returned values if non-empty, otherwise keep defaults
        if (d.volSlabEntries && Array.isArray(d.volSlabEntries) && d.volSlabEntries.length > 0) {
          $page.variables.volSlabEntries = d.volSlabEntries;
        }
        if (d.colaEntries && Array.isArray(d.colaEntries) && d.colaEntries.length > 0) {
          var grpEntries = groupColaEntries(d.colaEntries);
          $page.variables.colaEntries = grpEntries;
          $page.variables.colaEntriesADP.data = grpEntries;
          // Cache the raw per-country rows; groupColaEntries re-groups them on the next load.
          try { localStorage.setItem('oc_colaEntries_' + rcId, JSON.stringify(d.colaEntries)); } catch(e) {}
        } else {
          try {
            var storedSS = sessionStorage.getItem('oc_colaEntries_' + rcId);
            var storedLS = localStorage.getItem('oc_colaEntries_' + rcId);
            var stored = storedSS || storedLS;
            if (stored !== null) {
              var parsed = JSON.parse(stored);
              var grpParsed = groupColaEntries(Array.isArray(parsed) ? parsed : []);
              if (grpParsed.length > 0) {
                $page.variables.colaEntries = grpParsed;
                $page.variables.colaEntriesADP.data = grpParsed;
              }
            }
          } catch(e) {}
        }

      } catch (err) {
        console.warn('[loadAdditionalInfoChain] Could not load additional info:', err.message);
      }
    }
  }

  return loadAdditionalInfoChain;
});
