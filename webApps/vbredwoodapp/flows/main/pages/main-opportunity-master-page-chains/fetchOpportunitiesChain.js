/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchOpportunitiesChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        // Fetch opportunities and active customers in parallel
        var results = await Promise.all([
          Actions.callRest(context, { endpoint: 'oc_masters/listOpportunities' }),
          Actions.callRest(context, { endpoint: 'oc_lov/lovActiveCustomers' })
        ]);

        var oppResp    = results[0];
        var clientResp = results[1];

        // Build a customer_id -> name map first so opportunity rows can show the
        // client name (the listOpportunities feed returns client_id only).
        var clientNameById = {};
        if (clientResp.ok) {
          var clientItems = clientResp.body.items || [];
          $page.variables.clientOptionsADP.data = clientItems.map(function(c) {
            clientNameById[c.customer_id] = c.customer_name;
            return { value: c.customer_id, label: c.customer_name };
          });
        }

        if (oppResp.ok) {
          var opps = (oppResp.body.items || []).map(function(o) {
            return Object.assign({}, o, {
              client_name: o.client_name || clientNameById[o.client_id] || ''
            });
          });
          opps.sort(function(a, b) {
            return (a.opportunity_name || '').localeCompare(b.opportunity_name || '');
          });
          $page.variables.allOpportunities    = opps;
          $page.variables.opportunitiesADP.data = opps;
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to fetch opportunities: ' + oppResp.statusText,
            type: 'error', displayMode: 'transient'
          });
        }

      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load opportunities.',
          type: 'error', displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return fetchOpportunitiesChain;
});
