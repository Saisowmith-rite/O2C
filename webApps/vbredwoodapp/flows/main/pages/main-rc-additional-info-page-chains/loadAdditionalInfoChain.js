/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadAdditionalInfoChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rcId = $page.variables.rateCardId;
      if (!rcId) return;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/getAdditionalInfo',
          uriParams: { id: rcId }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var d = response.body;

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
        $page.variables.overtimeApplicable     = d.overtimeApplicable     || 'No';
        $page.variables.shiftApplicable        = d.shiftApplicable        || 'No';

        // Arrays: use returned values if non-empty, otherwise keep defaults
        if (d.volSlabEntries && Array.isArray(d.volSlabEntries) && d.volSlabEntries.length > 0) {
          $page.variables.volSlabEntries = d.volSlabEntries;
        }
        if (d.colaEntries && Array.isArray(d.colaEntries) && d.colaEntries.length > 0) {
          $page.variables.colaEntries = d.colaEntries;
        }

      } catch (err) {
        console.warn('[loadAdditionalInfoChain] Could not load additional info:', err.message);
      }
    }
  }

  return loadAdditionalInfoChain;
});
