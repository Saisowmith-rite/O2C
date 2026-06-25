/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Populates the add/edit-project dialog dropdowns from live master data and
   * builds name -> id lookup maps used on save:
   *   opportunity -> Opportunity master (oc.lov/opportunities)  [projOppMap]
   *   client      -> Customer master    (oc.lov/active-customers) [projClientMap]
   *   currency    -> Currency master    (oc.lov/active-currencies)
   */
  class loadProjLovsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      async function fetchItems(endpoint) {
        try {
          const res = await Actions.callRest(context, { endpoint });
          return (res.ok && res.body.items) ? res.body.items : [];
        } catch (e) { return []; }
      }

      const [opps, clients, currencies] = await Promise.all([
        fetchItems('oc_lov/lovOpportunities'),
        fetchItems('oc_lov/lovActiveCustomers'),
        fetchItems('oc_lov/lovActiveCurrencies')
      ]);

      const oppMap = {}, clientMap = {};
      $page.variables.oppOptionsADP.data = opps.map(function (o) {
        oppMap[o.opportunity_name] = o.opportunity_id;
        return { value: o.opportunity_name, label: o.opportunity_name };
      });
      $page.variables.clientOptionsADP.data = clients.map(function (c) {
        clientMap[c.customer_name] = c.customer_id;
        return { value: c.customer_name, label: c.customer_name };
      });
      $page.variables.currencyOptionsADP.data = currencies.map(function (c) {
        return { value: c.currency_code, label: c.currency_code };
      });

      $page.variables.projOppMap = oppMap;
      $page.variables.projClientMap = clientMap;
    }
  }

  return loadProjLovsChain;
});
