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

      // Country sync: oj-c-select-multiple (JET Core) does not always propagate via VB
      // reactive binding or ojValueAction in oj-bind-for-each templates.
      // Read the component's live DOM value directly — always authoritative when visible.
      try {
        var domSelects = document.querySelectorAll('oj-c-select-multiple[placeholder="Select countries"]');
        var liveEntries = $page.variables.colaEntries || [];

        colaRows = colaRows.map(function(row, idx) {
          if (row.country) { return row; }  // already captured via captureColaField

          var countryStr = '';

          // Priority 1: DOM element (most reliable — always reflects user's current selection)
          var el = domSelects[idx];
          if (el) {
            var domVal = el.value;
            if (domVal && domVal.length > 0) {
              countryStr = domVal.join(',');
            }
          }

          // Priority 2: page variable via VB two-way binding
          if (!countryStr) {
            var live = liveEntries[idx];
            if (live) {
              var c = live.country;
              countryStr = Array.isArray(c) ? c.join(',') : (typeof c === 'string' ? c.trim() : '');
            }
          }

          return countryStr ? Object.assign({}, row, { country: countryStr }) : row;
        });
      } catch(e) {}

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
