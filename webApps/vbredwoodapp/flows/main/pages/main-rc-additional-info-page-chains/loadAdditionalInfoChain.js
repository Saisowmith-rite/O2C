/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadAdditionalInfoChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        var cResp = await Actions.callRest(context, { endpoint: 'oc_lov/lovActiveCountries' });
        if (cResp.ok) {
          $page.variables.colaCountriesADP.data = (cResp.body.items || []).map(function(c) {
            return { value: c.country_name, label: c.country_name };
          });
        }
      } catch (e) { /* no-op */ }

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
              $page.variables.colaEntries = pending.colaEntries.map(function(e) {
                var c = e.country;
                if (!Array.isArray(c)) {
                  c = (typeof c === 'string' && c.trim()) ? c.split(',') : [];
                }
                return Object.assign({}, e, { country: c });
              });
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
        // Normalise COLA entries: DB stores country as a string, multi-select needs an array
        function normaliseColaCountry(entries) {
          return (entries || []).map(function(e) {
            var country = e.country;
            if (!Array.isArray(country)) {
              country = (typeof country === 'string' && country.trim()) ? country.split(',') : [];
            }
            return Object.assign({}, e, { country: country });
          });
        }

        if (d.colaEntries && Array.isArray(d.colaEntries) && d.colaEntries.length > 0) {
          var normEntries = normaliseColaCountry(d.colaEntries);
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
              $page.variables.colaEntries = normParsed.length > 0 ? normParsed : [];
            }
          } catch(e) {}
        }

      } catch (err) {
        console.warn('[loadAdditionalInfoChain] Could not load additional info:', err.message);
      }

      // VB Studio lowercases event names in templates (on-oj-value-action → 'ojvalueaction'),
      // but JET Core fires 'ojValueAction' (camelCase). They never match.
      // Fix: attach a native document listener with the correct casing, capture phase.
      if (window._colaCountryHandler) {
        document.removeEventListener('ojValueAction', window._colaCountryHandler, true);
      }
      window._colaCountryHandler = function(e) {
        if (!e.target || e.target.tagName !== 'OJ-C-SELECT-MULTIPLE') { return; }
        console.log('[COLA DEBUG] ojValueAction fired! detail:', JSON.stringify(e.detail));
        var allSelects = document.querySelectorAll('oj-c-select-multiple');
        var idx = Array.prototype.indexOf.call(allSelects, e.target);
        var entries = $page.variables.colaEntries || [];
        var entry = entries[idx];
        if (!entry) { console.log('[COLA DEBUG] no entry at idx', idx); return; }
        var val = (e.detail && e.detail.value !== undefined) ? e.detail.value : null;
        if (val === null) { console.log('[COLA DEBUG] val is null, skipping'); return; }
        window._colaLive = window._colaLive || {};
        window._colaLive[entry.entryNo] = window._colaLive[entry.entryNo] || {};
        window._colaLive[entry.entryNo].country = Array.isArray(val) ? val : [val];
        console.log('[COLA DEBUG] stored country in _colaLive:', JSON.stringify(window._colaLive[entry.entryNo].country));
      };
      document.addEventListener('ojValueAction', window._colaCountryHandler, true);
      console.log('[COLA DEBUG] ojValueAction listener registered');
    }
  }

  return loadAdditionalInfoChain;
});
