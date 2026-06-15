/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadGeneralInputsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/getGeneralInputs',
          uriParams: { id: estimationId }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var data = response.body || {};

        /* Map backend response into gi_values structure */
        var FIELDS = ['travel', 'contingency', 'commissions', 'innovFund',
                      'mgmtOverheads', 'sgaCosts', 'annualRateDiscount', 'contractorCOLA'];

        var vals = JSON.parse(JSON.stringify($page.variables.gi_values || {}));

        FIELDS.forEach(function(f) {
          if (Array.isArray(data[f]) && data[f].length > 0) {
            vals[f] = data[f].concat([0, 0, 0, 0, 0, 0]).slice(0, 6);
          }
        });

        $page.variables.gi_values    = vals;
        $page.variables.gi_countries = Array.isArray(data.applicableCountries) ? data.applicableCountries : [];
        $page.variables.gi_country   = (Array.isArray(data.applicableCountries) && data.applicableCountries.length)
                                         ? String(data.applicableCountries[0]) : '';

        /* If backend returns year structure info, use it (overrides date computation) */
        if (data.year_count != null) {
          $page.variables.gi_yearCount = Math.min(5, Math.max(1, Number(data.year_count)));
        }
        if (data.has_year0 != null) {
          $page.variables.gi_hasYear0 = Boolean(data.has_year0);
        }

      } catch (err) {
        /* Silently ignore — endpoint not yet built; defaults will be used */
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadGeneralInputsChain;
});
