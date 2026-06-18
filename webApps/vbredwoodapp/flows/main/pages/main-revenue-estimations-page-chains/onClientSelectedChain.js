/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class onClientSelectedChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var selectedName = $page.variables.newEst_client;
      if (!selectedName) {
        $page.variables.newEst_currency       = null;
        $page.variables.newEst_contractNumber = '';
        $page.variables.newEst_projectNumber  = '';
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
        $page.variables.newEst_currency       = null;
        $page.variables.newEst_contractNumber = '';
        $page.variables.newEst_projectNumber  = '';

        // Auto-populate Currency and Contract Number from the first approved rate card
        // Filter client-side too in case the server ignores query params
        if (rcResp.ok) {
          var allRc   = rcResp.body.items || [];
          var clientL = selectedName.toLowerCase();
          var rcItems = allRc.filter(function(rc) {
            return rc.status === 'Approved' &&
                   (rc.client_name || '').toLowerCase() === clientL;
          });
          if (rcItems.length === 0) rcItems = allRc.filter(function(rc) { return rc.status === 'Approved'; });
          if (rcItems.length > 0) {
            var firstRc = rcItems[0];
            console.log('[DEBUG] firstRc keys:', JSON.stringify(firstRc));
            if (firstRc.currency_code)   $page.variables.newEst_currency       = firstRc.currency_code;
            if (firstRc.contract_number) $page.variables.newEst_contractNumber = firstRc.contract_number;
          }
        }

        // Auto-populate Project Number from the first matched project
        if (projectsResp && projectsResp.ok) {
          var projectItems = projectsResp.body.items || [];
          console.log('[DEBUG] firstProject keys:', projectItems.length > 0 ? JSON.stringify(projectItems[0]) : 'none');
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
