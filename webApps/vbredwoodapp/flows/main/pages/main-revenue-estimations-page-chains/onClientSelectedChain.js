/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class onClientSelectedChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var selectedName = $page.variables.newEst_client;
      if (!selectedName) {
        $page.variables.newEst_model          = null;
        $page.variables.newEst_currency       = null;
        $page.variables.newEst_contractNumber = '';
        $page.variables.newEst_projectNumber  = '';
        $page.variables.newEst_startDate      = '';
        $page.variables.newEst_endDate        = '';
        return;
      }

      // Resolve customer_id from cached master data
      var customers   = $page.variables.masterCustomersRaw || [];
      var customerObj = customers.find(function(c) { return c.customer_name === selectedName; });
      var customerId  = customerObj ? customerObj.customer_id : null;

      try {
        // Fetch approved rate cards (currency + contract) and projects (project number) in parallel
        var calls = [
          Actions.callRest(context, {
            endpoint:   'oc_ratecard/listRateCards',
            uriParams:  {},
            parameters: { client_name: selectedName, status: 'Approved' }
          })
        ];

        if (customerId) {
          calls.push(
            Actions.callRest(context, {
              endpoint:   'oc_lov/lovProjectsWithApprovedRatecard',
              uriParams:  {},
              parameters: { customer_id: customerId }
            })
          );
        }

        var results       = await Promise.all(calls);
        var rcResp        = results[0];
        var projectsResp  = calls.length > 1 ? results[1] : null;

        // Clear dependent fields now (after fetch) to avoid flash of empty values
        $page.variables.newEst_model          = null;
        $page.variables.newEst_currency       = null;
        $page.variables.newEst_contractNumber = '';
        $page.variables.newEst_projectNumber  = '';
        $page.variables.newEst_startDate      = '';
        $page.variables.newEst_endDate        = '';

        // Auto-populate from the matched approved rate card
        if (rcResp.ok) {
          var allRc   = rcResp.body.items || [];
          var clientL = selectedName.toLowerCase();
          var oppName = ($page.variables.newEst_opportunity || '').toLowerCase();

          // Priority 1: match both client AND opportunity name
          var rcItems = oppName ? allRc.filter(function(rc) {
            return rc.status === 'Approved' &&
                   (rc.client_name || '').toLowerCase() === clientL &&
                   (rc.opportunity_name || '').toLowerCase() === oppName;
          }) : [];

          // Priority 2: client match only
          if (rcItems.length === 0) {
            rcItems = allRc.filter(function(rc) {
              return rc.status === 'Approved' &&
                     (rc.client_name || '').toLowerCase() === clientL;
            });
          }

          // Priority 3: any approved rate card
          if (rcItems.length === 0) rcItems = allRc.filter(function(rc) { return rc.status === 'Approved'; });

          if (rcItems.length > 0) {
            var firstRc = rcItems[0];
            if (firstRc.revenue_model)        $page.variables.newEst_model          = firstRc.revenue_model;
            if (firstRc.currency_code)        $page.variables.newEst_currency       = firstRc.currency_code;
            if (firstRc.contract_number)      $page.variables.newEst_contractNumber = firstRc.contract_number;
            if (firstRc.effective_start_date) $page.variables.newEst_startDate      = firstRc.effective_start_date;
            if (firstRc.effective_end_date)   $page.variables.newEst_endDate        = firstRc.effective_end_date;
          }
        }

        // Auto-populate Project Number from the first matched project
        if (projectsResp && projectsResp.ok) {
          var projectItems = projectsResp.body.items || [];
          if (projectItems.length > 0 && projectItems[0].project_number) {
            $page.variables.newEst_projectNumber = projectItems[0].project_number;
          }
        }

      } catch (err) {
        if (err.name === 'AbortError') return;
        // Non-blocking — auto-fill failure should not block the user from proceeding
        console.warn('onClientSelectedChain: failed to auto-fill fields', err.message);
      }
    }
  }

  return onClientSelectedChain;
});
