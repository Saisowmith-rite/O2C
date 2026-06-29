/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Populates the add/edit-project dialog dropdowns from live master data and
   * builds the lookup maps used on save:
   *   client      -> Customer master    (oc.lov/active-customers)   [projClientMap]
   *   opportunity -> Opportunity master (oc.lov/opportunities)      [projOppMap / projOppCodeMap]
   *   currency    -> Currency master    (oc.lov/active-currencies)
   *
   * The full opportunity list (each carrying client_id + code) is kept in
   * $page.variables.allOpps and filtered client-side when a client is selected —
   * the same preload-then-filter pattern used for the item -> unit mapping on the
   * rate-card line dialog. The Opportunity dropdown starts empty until a client
   * is picked.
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

      const oppMap = {}, oppCodeMap = {}, oppModelMap = {}, oppOrderMap = {}, clientMap = {};

      // Keep full opportunity objects (with client_id) for client-side filtering;
      // opportunity_name is globally unique, so name-keyed maps are safe.
      $page.variables.allOpps = opps.map(function (o) {
        oppMap[o.opportunity_name] = o.opportunity_id;
        oppCodeMap[o.opportunity_name] = o.opportunity_code;
        // revenue_model resolved from the opportunity's rate card (client + opportunity).
        oppModelMap[o.opportunity_name] = o.revenue_model || '';
        // Order ID already tagged to the opportunity (null until first generated).
        oppOrderMap[o.opportunity_name] = o.order_id || '';
        return {
          opportunity_id: o.opportunity_id,
          opportunity_code: o.opportunity_code,
          opportunity_name: o.opportunity_name,
          client_id: o.client_id
        };
      });
      $page.variables.oppOptionsADP.data = [];

      $page.variables.clientOptionsADP.data = clients.map(function (c) {
        clientMap[c.customer_name] = c.customer_id;
        return { value: c.customer_name, label: c.customer_name };
      });
      $page.variables.currencyOptionsADP.data = currencies.map(function (c) {
        return { value: c.currency_code, label: c.currency_code };
      });

      $page.variables.projOppMap = oppMap;
      $page.variables.projOppCodeMap = oppCodeMap;
      $page.variables.projOppModelMap = oppModelMap;
      $page.variables.projOppOrderMap = oppOrderMap;
      $page.variables.projClientMap = clientMap;
    }
  }

  return loadProjLovsChain;
});
