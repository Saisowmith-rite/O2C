/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class onClientSelectedChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var selectedName    = $page.variables.newEst_client;
      var opportunityId   = $page.variables.newEst_opportunityId;   // set when opp is selected from LOV
      // Capture model the user may have pre-selected before choosing opportunity
      var preSelectedModel = $page.variables.newEst_model || null;

      // Clear all auto-filled fields first
      $page.variables.newEst_rateCardId     = null;
      $page.variables.newEst_model          = null;
      $page.variables.newEst_currency       = null;
      $page.variables.newEst_contractNumber = '';
      $page.variables.newEst_projectNumber  = '';
      $page.variables.newEst_startDate      = '';
      $page.variables.newEst_endDate        = '';

      if (!selectedName) return;

      // Resolve customer_id for the project LOV call
      var customers   = $page.variables.masterCustomersRaw || [];
      var customerObj = customers.find(function(c) { return c.customer_name === selectedName; });
      var customerId  = customerObj ? customerObj.customer_id : null;

      try {
        var toDate = function(v) { return v ? v.substring(0, 10) : ''; };

        // ── Rate card lookup ──────────────────────────────────────────────────
        // When an opportunity is selected from the LOV, use its opportunity_id
        // for a direct FK query — no name-based guessing.
        // When only client name is known (freetext entry), fall back to
        // client-name filter + local priority matching.
        var rcResp;
        var firstRc = null;

        if (opportunityId) {
          // Direct FK match: all rate cards for this opportunity
          rcResp = await Actions.callRest(context, {
            endpoint:   'oc_ratecard/listRateCards',
            uriParams:  {},
            parameters: { opportunity_id: Number(opportunityId) }
          });
          if (rcResp.ok) {
            var items = rcResp.body.items || [];
            // If user pre-selected a revenue model, find the RC for that model;
            // otherwise fall back to the first (newest) rate card.
            if (preSelectedModel && items.length > 1) {
              firstRc = items.find(function(rc) {
                return rc.revenue_model === preSelectedModel;
              }) || items[0];
            } else {
              firstRc = items.length ? items[0] : null;
            }
          }
        } else {
          // Freetext opportunity — fetch by client name then prioritise by name match
          rcResp = await Actions.callRest(context, {
            endpoint:   'oc_ratecard/listRateCards',
            uriParams:  {},
            parameters: { client_name: selectedName }
          });
          if (rcResp.ok) {
            var allRc   = rcResp.body.items || [];
            var clientL = selectedName.toLowerCase();
            var oppName = ($page.variables.newEst_opportunity || '').toLowerCase();

            // Priority 1: client + opportunity name match (any status)
            var rcItems = oppName ? allRc.filter(function(rc) {
              return (rc.client_name || '').toLowerCase() === clientL &&
                     (rc.opportunity_name || '').toLowerCase() === oppName;
            }) : [];

            // Priority 2: client match, Approved only
            if (!rcItems.length) {
              rcItems = allRc.filter(function(rc) {
                return rc.status === 'Approved' &&
                       (rc.client_name || '').toLowerCase() === clientL;
              });
            }

            // Priority 3: any Approved rate card in the response
            if (!rcItems.length) {
              rcItems = allRc.filter(function(rc) { return rc.status === 'Approved'; });
            }

            firstRc = rcItems.length ? rcItems[0] : null;
          }
        }

        if (firstRc) {
          // Store the exact rate card ID — sent to DB on estimation create
          $page.variables.newEst_rateCardId     = firstRc.rate_card_id;
          if (firstRc.revenue_model)        $page.variables.newEst_model          = firstRc.revenue_model;
          if (firstRc.currency_code)        $page.variables.newEst_currency       = firstRc.currency_code;
          if (firstRc.contract_number)      $page.variables.newEst_contractNumber = firstRc.contract_number;
          if (firstRc.effective_start_date) $page.variables.newEst_startDate      = toDate(firstRc.effective_start_date);
          if (firstRc.effective_end_date)   $page.variables.newEst_endDate        = toDate(firstRc.effective_end_date);
        }

        // ── Project number lookup ─────────────────────────────────────────────
        if (customerId) {
          var projResp = await Actions.callRest(context, {
            endpoint:   'oc_lov/lovProjectsWithApprovedRatecard',
            uriParams:  {},
            parameters: { customer_id: customerId }
          });
          if (projResp.ok) {
            var projectItems = projResp.body.items || [];
            if (projectItems.length && projectItems[0].project_number) {
              $page.variables.newEst_projectNumber = projectItems[0].project_number;
            }
          }
        }

      } catch (err) {
        if (err.name === 'AbortError') return;
        console.warn('onClientSelectedChain: failed to auto-fill fields', err.message);
      }
    }
  }

  return onClientSelectedChain;
});
