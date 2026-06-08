/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveAndReturnChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rcId = $page.variables.rateCardId;

      // Extract plain JS values — $page.variables may return VB reactive proxies
      var volSlabs;
      try { volSlabs = JSON.parse(JSON.stringify($page.variables.volSlabEntries || [])); } catch(e) { volSlabs = []; }
      var colaRows = $page.functions.getColaRowsForSave($page);

      // Country sync debug
      try {
        var domSelects = document.querySelectorAll('oj-c-select-multiple');
        var liveEntries = $page.variables.colaEntries || [];

        console.log('[COLA DEBUG] _colaLive:', JSON.stringify(window._colaLive));
        console.log('[COLA DEBUG] domSelects count:', domSelects.length);
        console.log('[COLA DEBUG] colaEntries from page var:', JSON.stringify(liveEntries));

        colaRows = colaRows.map(function(row, idx) {
          // Only skip if country is already a non-empty STRING (not {}, [], null, etc.)
          if (typeof row.country === 'string' && row.country.trim()) {
            console.log('[COLA DEBUG] row', idx, 'already has country:', row.country);
            return row;
          }

          var countryStr = '';
          var el = domSelects[idx];
          if (el) {
            // Try el.value first
            var rawVal = el.value;
            var domVal;
            try {
              if (Array.isArray(rawVal)) {
                domVal = rawVal;
              } else if (rawVal && typeof rawVal === 'object') {
                domVal = [];  // VB may return {} proxy — use valueOptions below
              } else {
                domVal = [];
              }
            } catch(e2) { domVal = []; }
            console.log('[COLA DEBUG] row', idx, 'el.value:', JSON.stringify(rawVal), 'domVal:', JSON.stringify(domVal));
            if (domVal.length > 0) { countryStr = domVal.join(','); }

            // Fallback: el.valueOptions (not overridden by VB binding)
            if (!countryStr) {
              try {
                var valOpts = el.valueOptions;
                console.log('[COLA DEBUG] row', idx, 'el.valueOptions:', JSON.stringify(valOpts));
                if (Array.isArray(valOpts) && valOpts.length > 0) {
                  countryStr = valOpts.map(function(o) { return String(o.key !== undefined ? o.key : (o.value || '')); }).filter(Boolean).join(',');
                }
              } catch(e3) {}
            }
          } else {
            console.log('[COLA DEBUG] row', idx, 'no DOM element found');
          }

          if (!countryStr) {
            var live = liveEntries[idx];
            if (live) {
              var c = live.country;
              if (Array.isArray(c) && c.length > 0) { countryStr = c.join(','); }
              else if (typeof c === 'string' && c.trim()) { countryStr = c.trim(); }
              console.log('[COLA DEBUG] row', idx, 'page variable country:', countryStr);
            }
          }

          return countryStr ? Object.assign({}, row, { country: countryStr }) : row;
        });

        console.log('[COLA DEBUG] colaRows after country sync:', JSON.stringify(colaRows.map(function(r){ return {entryNo: r.entryNo, country: r.country}; })));
      } catch(e) { console.error('[COLA DEBUG] error:', e); }

      var payload = {
        flatDiscountOnsite:     $page.variables.flatDiscountOnsite,
        flatDiscountOffshore:   $page.variables.flatDiscountOffshore,
        volDiscountApplicable:  $page.variables.volDiscountApplicable || 'No',
        discountFrequency:      $page.variables.discountFrequency     || 'Quarterly',
        volDiscountType:        $page.variables.volDiscountType       || 'Flat Rate',
        volFlatDiscount:        $page.variables.volFlatDiscount,
        volSlabEntries:         volSlabs,
        cappedHoursOnsite:      $page.variables.cappedHoursOnsite,
        cappedHoursOffshore:    $page.variables.cappedHoursOffshore,
        colaEntries:            colaRows,
        billingCapPeriod:       $page.variables.billingCapPeriod      || 'Month',
        billingCapDayAmt:       $page.variables.billingCapDayAmt,
        billingCapWeekAmt:      $page.variables.billingCapWeekAmt,
        billingCapFortnightAmt: $page.variables.billingCapFortnightAmt,
        billingCapMonthAmt:     $page.variables.billingCapMonthAmt,
        billingCapYearAmt:      $page.variables.billingCapYearAmt,
        overtimeApplicable:     $page.variables.overtimeApplicable    || 'No',
        shiftApplicable:        $page.variables.shiftApplicable       || 'No',
        leaveLossCoverage:      $page.variables.leaveLossCoverage     || 'No'
      };

      if (!rcId) {
        // Deep-clone to strip VB reactive proxies before storing across page navigation
        try { window._pendingAdditionalInfo = JSON.parse(JSON.stringify(payload)); } catch(e) { window._pendingAdditionalInfo = payload; }
        await Actions.navigateToPage(context, { page: 'main-rc-detail' });
        return;
      }

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/saveAdditionalInfo',
          uriParams: { id: rcId },
          body: payload
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        try { localStorage.setItem('oc_colaEntries_' + rcId, JSON.stringify(colaRows)); } catch(e) {}
        try { sessionStorage.setItem('oc_colaEntries_' + rcId, JSON.stringify(colaRows)); } catch(e) {}

        await Actions.fireNotificationEvent(context, {
          summary: 'Saved',
          message: 'Additional information saved successfully.',
          type: 'confirmation',
          displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to save additional information.',
          type: 'error',
          displayMode: 'transient'
        });
        return;
      }

      await Actions.navigateToPage(context, {
        page: 'main-rc-detail',
        params: { rateCardId: rcId }
      });
    }
  }

  return saveAndReturnChain;
});
