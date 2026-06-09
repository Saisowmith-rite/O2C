/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadAdditionalInfoChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      // ── 1. Fetch active countries (always, before rendering any select) ───────
      try {
        var cResp = await Actions.callRest(context, { endpoint: 'oc_lov/lovActiveCountries' });
        if (cResp.ok) {
          $page.variables.colaCountriesADP.data = (cResp.body.items || []).map(function(c) {
            return { value: c.country_name, label: c.country_name };
          });
        }
      } catch (e) { /* no-op */ }

      // ── 2. Register ojValueAction listener (always — new AND existing rate cards) ─
      // VB Studio lowercases event names in templates, so on-oj-value-action never fires.
      // Attach a native capture-phase document listener with the correct camelCase event name.
      if (window._colaCountryHandler) {
        document.removeEventListener('ojValueAction', window._colaCountryHandler, true);
      }
      window._colaCountryHandler = function(e) {
        if (!e.target || e.target.tagName !== 'OJ-C-SELECT-MULTIPLE') { return; }
        var allSelects = document.querySelectorAll('oj-c-select-multiple');
        var idx = Array.prototype.indexOf.call(allSelects, e.target);
        var entries = $page.variables.colaEntries || [];
        var entry = entries[idx];
        if (!entry) { return; }
        var val = (e.detail && e.detail.value !== undefined) ? e.detail.value : null;
        if (val === null) { return; }
        var arr = Array.isArray(val) ? val : [val];
        window._colaLive = window._colaLive || {};
        window._colaLive[entry.entryNo] = window._colaLive[entry.entryNo] || {};
        window._colaLive[entry.entryNo].country = arr;
        window._colaDisplay = window._colaDisplay || {};
        window._colaDisplay[entry.entryNo] = arr;
      };
      document.addEventListener('ojValueAction', window._colaCountryHandler, true);

      // ── helper: normalise country string → array ──────────────────────────────
      function toCountryArr(c) {
        if (Array.isArray(c) && c.length > 0) return c;
        if (typeof c === 'string' && c.trim()) return c.split(',');
        return [];
      }

      // ── helper: pre-populate _colaLive (save) and _colaDisplay (display) ────────
      // _colaLive  → authoritative source for getColaRowsForSave
      // _colaDisplay → authoritative source for getColaCountry display binding
      // Both are plain JS objects — VB reactive proxies never touch them, so
      // Array.isArray() always works and no JSON round-trip is needed.
      function seedColaLive(entries) {
        window._colaLive    = window._colaLive    || {};
        window._colaDisplay = {};                        // reset on every page load
        (entries || []).forEach(function(e) {
          var arr = toCountryArr(e.country);
          if (arr.length > 0) {
            window._colaLive[e.entryNo] = window._colaLive[e.entryNo] || {};
            window._colaLive[e.entryNo].country = arr;
          }
          window._colaDisplay[e.entryNo] = arr;          // store even empty arrays
        });
      }

      // ── 3a. New rate card — restore from _pendingAdditionalInfo ───────────────
      var rcId = $page.variables.rateCardId;
      if (!rcId) {
        var pending = window._pendingAdditionalInfo;
        if (pending) {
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
              var restored = pending.colaEntries.map(function(e) {
                return Object.assign({}, e, { country: toCountryArr(e.country) });
              });
              // Seed _colaLive BEFORE setting colaEntries so the value is available
              // immediately when the oj-c-select-multiple components are created.
              seedColaLive(restored);
              $page.variables.colaEntries = restored;
            }
          } catch(e) {
            console.warn('[loadAdditionalInfoChain] Error restoring pending data:', e.message);
          }
        }
        // Reveal COLA rows only after countries ADP and entries are both ready.
        $page.variables.isColaCountriesLoaded = true;
        return;
      }

      // ── 3b. Existing rate card — load from API ────────────────────────────────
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

        if (d.volSlabEntries && Array.isArray(d.volSlabEntries) && d.volSlabEntries.length > 0) {
          $page.variables.volSlabEntries = d.volSlabEntries;
        }

        function normaliseColaCountry(entries) {
          return (entries || []).map(function(e) {
            return Object.assign({}, e, { country: toCountryArr(e.country) });
          });
        }

        if (d.colaEntries && Array.isArray(d.colaEntries) && d.colaEntries.length > 0) {
          var normEntries = normaliseColaCountry(d.colaEntries);
          seedColaLive(normEntries);
          $page.variables.colaEntries = normEntries;
          try { localStorage.setItem('oc_colaEntries_' + rcId, JSON.stringify(normEntries)); } catch(e) {}
        } else {
          try {
            var storedSS = sessionStorage.getItem('oc_colaEntries_' + rcId);
            var storedLS = localStorage.getItem('oc_colaEntries_' + rcId);
            var stored = storedSS || storedLS;
            if (stored !== null) {
              var parsed = JSON.parse(stored);
              var normParsed = normaliseColaCountry(Array.isArray(parsed) ? parsed : []);
              if (normParsed.length > 0) {
                seedColaLive(normParsed);
                $page.variables.colaEntries = normParsed;
              }
            }
          } catch(e) {}
        }

      } catch (err) {
        console.warn('[loadAdditionalInfoChain] Could not load additional info:', err.message);
      }

      // Reveal COLA rows only after countries ADP and entries are both ready.
      $page.variables.isColaCountriesLoaded = true;
    }
  }

  return loadAdditionalInfoChain;
});
