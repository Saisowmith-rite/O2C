/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  // Triggered (via newEst_autofillTrigger) when an Opportunity is selected in the
  // New Estimation dialog. Rate-card-derived fields (rate card, currency, model,
  // contract, dates) are auto-filled inline by the dropdown's on-oj-value-action,
  // so this chain only fills the Project Number for the selected client.
  class onClientSelectedChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var selectedName = $page.variables.newEst_client;
      if (!selectedName) return;

      var customers   = $page.variables.masterCustomersRaw || [];
      var customerObj = customers.find(function(c) { return c.customer_name === selectedName; });
      var customerId  = customerObj ? customerObj.customer_id : null;
      if (!customerId) return;

      try {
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
      } catch (err) {
        if (err.name === 'AbortError') return;
        console.warn('onClientSelectedChain: project number lookup failed', err.message);
      }
    }
  }

  return onClientSelectedChain;
});
