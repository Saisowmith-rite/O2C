/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class resolveCorpRateChain extends ActionChain {

    /* Populate newRls_corpRate from Corp Rate Master for the selected staffed
     * role + grade + country, preferring a row already in the Rate Card's
     * currency. When only an other-currency row exists, convert it via
     * oc_conversion_factor; when no conversion rate exists either, fall back
     * to the raw value and warn the user instead of silently showing a
     * cost in the wrong currency. */
    async run(context) {
      const { $page } = context;
      var staffedName  = $page.variables.newRls_roleName;
      var staffedGrade = $page.variables.newRls_grade;
      var countryId    = $page.variables.newRls_country;
      if (!staffedName || !countryId) return;

      var rateCardCurrency = $page.variables.currencyCode;
      var corpRows = $page.variables.corpRateMasterRaw || [];

      var candidates = corpRows.filter(function (r) {
        if (r.role_name !== staffedName || r.country_id != countryId) return false;
        return !staffedGrade || r.grade === staffedGrade;
      });
      /* Grade didn't narrow the field down (e.g. edit mode with no grade yet) —
         fall back to role + country only, same as the previous inline logic. */
      if (!candidates.length) {
        candidates = corpRows.filter(function (r) {
          return r.role_name === staffedName && r.country_id == countryId;
        });
      }
      if (!candidates.length) return;

      var exactMatch = candidates.find(function (r) { return r.currency_code === rateCardCurrency; });
      if (exactMatch && exactMatch.cost_per_hr != null) {
        $page.variables.newRls_corpRate = String(exactMatch.cost_per_hr);
        return;
      }

      /* No row already in the Rate Card currency — try converting the first
         other-currency match via oc_conversion_factor. */
      var otherMatch = candidates[0];
      if (!otherMatch || otherMatch.cost_per_hr == null) return;

      function latest(rows) {
        var sorted = rows.slice().sort(function (a, b) {
          return String(b.effective_start_date).localeCompare(String(a.effective_start_date));
        });
        return sorted[0];
      }

      var cfRows = $page.variables.conversionFactorsRaw || [];
      /* Conversion factors are commonly maintained in one direction only — prefer a
         direct row (source → rate card currency), but fall back to the inverse row
         (rate card currency → source) and invert the rate, rather than reporting
         "no conversion found" when the data to compute one already exists. */
      var directFactor = latest(cfRows.filter(function (f) {
        return f.currency_from === otherMatch.currency_code &&
               f.currency_to   === rateCardCurrency &&
               f.status        === 'Active';
      }));
      var inverseFactor = latest(cfRows.filter(function (f) {
        return f.currency_from === rateCardCurrency &&
               f.currency_to   === otherMatch.currency_code &&
               f.status        === 'Active';
      }));

      if (directFactor || inverseFactor) {
        /* multiplier and divisor are independent, standalone rates for the two
           directions (not a fraction to combine) — divide by whichever field
           matches the direction actually needed:
             Direct row  (source → rate card currency): amount / divisor.
             Inverse row (rate card currency → source):  amount / multiplier. */
        var factor     = directFactor || inverseFactor;
        var multiplier = Number(factor.multiplier_rate);
        var divisor    = Number(factor.divisor) || 1;
        var converted  = directFactor
          ? Math.round((otherMatch.cost_per_hr / divisor)    * 100) / 100
          : Math.round((otherMatch.cost_per_hr / multiplier) * 100) / 100;
        $page.variables.newRls_corpRate = String(converted);
        await Actions.fireNotificationEvent(context, {
          summary: 'Corporate cost converted',
          message: 'Converted from ' + otherMatch.currency_code + ' to ' + rateCardCurrency +
                    ' using ' + factor.currency_from + '→' + factor.currency_to +
                    ' rate (' + (directFactor ? 'divisor ' + divisor : 'multiplier ' + multiplier) + ').',
          type: 'info',
          displayMode: 'transient'
        });
      } else {
        $page.variables.newRls_corpRate = String(otherMatch.cost_per_hr);
        await Actions.fireNotificationEvent(context, {
          summary: 'Corporate cost not converted',
          message: 'No corp rate in ' + rateCardCurrency + ' and no conversion rate found for ' +
                    otherMatch.currency_code + ' → ' + rateCardCurrency +
                    ' — showing unconverted ' + otherMatch.currency_code + ' value.',
          type: 'warning',
          displayMode: 'transient'
        });
      }
    }
  }

  return resolveCorpRateChain;
});
