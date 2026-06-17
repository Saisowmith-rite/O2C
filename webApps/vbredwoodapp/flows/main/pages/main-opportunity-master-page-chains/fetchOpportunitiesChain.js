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

        if (oppResp.ok) {
          var opps = oppResp.body.items || [];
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

        if (clientResp.ok) {
          var clients = (clientResp.body.items || []).map(function(c) {
            return { value: c.customer_id, label: c.customer_name };
          });
          $page.variables.clientOptionsADP.data = clients;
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
