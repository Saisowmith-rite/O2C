/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Populates the add/edit-project dialog dropdowns from live master data and
   * builds name -> id lookup maps used on save:
   *   client      -> Customer master    (oc.lov/active-customers) [projClientMap]
   *   currency    -> Currency master    (oc.lov/active-currencies)
   *
   * Opportunities are NOT loaded here — they are fetched per-client from
   * oc.lov/opportunities?customer_id=… by loadOppsForClientChain when a client
   * is selected in the dialog.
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

      const [clients, currencies] = await Promise.all([
        fetchItems('oc_lov/lovActiveCustomers'),
        fetchItems('oc_lov/lovActiveCurrencies')
      ]);

      const clientMap = {};
      $page.variables.clientOptionsADP.data = clients.map(function (c) {
        clientMap[c.customer_name] = c.customer_id;
        return { value: c.customer_name, label: c.customer_name };
      });
      $page.variables.currencyOptionsADP.data = currencies.map(function (c) {
        return { value: c.currency_code, label: c.currency_code };
      });

      $page.variables.projClientMap = clientMap;
    }
  }

  return loadProjLovsChain;
});
