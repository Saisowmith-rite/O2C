/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadAuditPageChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getCustomerAudit',
          parameters: { limit: 500, offset: 0 }
        });

        if (!response.ok) {
          console.warn('[loadAuditPageChain] Non-OK:', response.status);
          return;
        }

        var items = (response.body && response.body.items) || [];

        // Sort descending — newest first
        items.sort(function(a, b) {
          return (b.action_timestamp || '').localeCompare(a.action_timestamp || '');
        });

        $page.variables.allAuditLogs      = items;
        $page.variables.auditLogsADP.data = items;

        // Build Performed By filter options from distinct values
        var seen = {};
        var byOptions = [];
        items.forEach(function(r) {
          if (r.performed_by && !seen[r.performed_by]) {
            seen[r.performed_by] = true;
            byOptions.push({ value: r.performed_by, label: r.performed_by });
          }
        });
        $page.variables.performedByOptionsADP.data = byOptions;

      } catch (err) {
        console.error('[loadAuditPageChain] Error:', err);
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadAuditPageChain;
});
