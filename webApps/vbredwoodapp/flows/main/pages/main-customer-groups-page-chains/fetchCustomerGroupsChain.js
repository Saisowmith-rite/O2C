/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCustomerGroupsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        // Use fetch() directly — Actions.callRest goes through VBCS's internal
        // request cache and uriParams cannot append query strings (path-params only),
        // so the nocache buster was silently dropped and stale data was served.
        // limit=1000 overrides the ORDS auto-REST default page size (25).
        var BASE_URL = 'https://ords-sit.rite.digital/ords/o2c_uat';
        var resp = await fetch(
          BASE_URL + '/oc_customer_groups/?limit=1000&nocache=' + Date.now(),
          { credentials: 'include' }
        );

        if (resp.ok) {
          var data = await resp.json();
          var groups = data.items || [];
          // Descending by created_on so newly created groups appear at the top.
          groups.sort(function(a, b) {
            return (b.created_on || '').localeCompare(a.created_on || '');
          });

          $page.variables.allCustomerGroups = groups;
          $page.variables.customerGroupsADP.data = groups;

        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to fetch customer groups: ' + resp.statusText,
            type: 'error',
            displayMode: 'transient'
          });
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load customer groups.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return fetchCustomerGroupsChain;
});
