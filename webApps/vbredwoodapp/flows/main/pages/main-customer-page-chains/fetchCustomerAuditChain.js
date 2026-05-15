/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCustomerAuditChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getCustomerAudit',
          parameters: { limit: 200, offset: 0 }
        });

        if (!response.ok) {
          console.warn('[fetchCustomerAuditChain] Non-OK response:', response.status);
          return;
        }

        var items = (response.body && response.body.items) || [];

        // Sort descending by action_timestamp (most recent first)
        items.sort(function(a, b) {
          return (b.action_timestamp || '').localeCompare(a.action_timestamp || '');
        });

        $page.variables.allAuditLogs      = items;
        $page.variables.auditLogsADP.data = items;

      } catch (err) {
        console.warn('[fetchCustomerAuditChain] Error:', err);
      }
    }
  }

  return fetchCustomerAuditChain;
});
