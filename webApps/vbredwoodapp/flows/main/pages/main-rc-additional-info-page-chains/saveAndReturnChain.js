/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveAndReturnChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rcId = $page.variables.rateCardId;

      var volSlabs = $page.variables.volSlabEntries || [];
      var colaRows = $page.functions.getColaRowsForSave($page);
      console.log('[OC-COLA-SAVE] rcId:', rcId);
      console.log('[OC-COLA-SAVE] colaEntries page var:', JSON.stringify($page.variables.colaEntries));
      console.log('[OC-COLA-SAVE] _colaLive:', JSON.stringify(window._colaLive));
      console.log('[OC-COLA-SAVE] colaRows (final):', JSON.stringify(colaRows));

      var payload = {
        flatDiscountOnsite:     $page.variables.flatDiscountOnsite,
        flatDiscountOffshore:   $page.variables.flatDiscountOffshore,
        volDiscountType:        $page.variables.volDiscountType   || 'Flat Rate',
        volFlatDiscount:        $page.variables.volFlatDiscount,
        volSlabEntries:         volSlabs,
        cappedHoursOnsite:      $page.variables.cappedHoursOnsite,
        cappedHoursOffshore:    $page.variables.cappedHoursOffshore,
        colaEntries:            colaRows,
        billingCapPeriod:       $page.variables.billingCapPeriod  || 'Month',
        billingCapDayAmt:       $page.variables.billingCapDayAmt,
        billingCapWeekAmt:      $page.variables.billingCapWeekAmt,
        billingCapFortnightAmt: $page.variables.billingCapFortnightAmt,
        billingCapMonthAmt:     $page.variables.billingCapMonthAmt,
        billingCapYearAmt:      $page.variables.billingCapYearAmt,
        overtimeApplicable:     $page.variables.overtimeApplicable || 'No',
        shiftApplicable:        $page.variables.shiftApplicable    || 'No'
      };

      if (!rcId) {
        window._pendingAdditionalInfo = payload;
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
