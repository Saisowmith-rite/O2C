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

        // Build distinct filter options for Entity Type, Entity Name, Performed By, Old Value, New Value
        // Entity Type is derived from the data (not a fixed list) so every entity that logs
        // an audit row (Country, Currency, Item Grouping, Opportunity, …) appears automatically.
        var seenType = {}, seenName = {}, seenBy = {}, seenOld = {}, seenNew = {};
        var typeOptions = [], nameOptions = [], byOptions = [], oldOptions = [], newOptions = [];
        items.forEach(function(r) {
          if (r.entity_type && !seenType[r.entity_type]) {
            seenType[r.entity_type] = true;
            typeOptions.push({ value: r.entity_type, label: r.entity_type });
          }
          if (r.entity_name && !seenName[r.entity_name]) {
            seenName[r.entity_name] = true;
            nameOptions.push({ value: r.entity_name, label: r.entity_name });
          }
          if (r.performed_by && !seenBy[r.performed_by]) {
            seenBy[r.performed_by] = true;
            byOptions.push({ value: r.performed_by, label: r.performed_by });
          }
          if (r.old_value && !seenOld[r.old_value]) {
            seenOld[r.old_value] = true;
            oldOptions.push({ value: r.old_value, label: r.old_value });
          }
          if (r.new_value && !seenNew[r.new_value]) {
            seenNew[r.new_value] = true;
            newOptions.push({ value: r.new_value, label: r.new_value });
          }
        });
        typeOptions.sort(function(a, b) { return a.label.localeCompare(b.label); });
        $page.variables.entityTypeOptionsADP.data  = typeOptions;
        $page.variables.entityNameOptionsADP.data  = nameOptions;
        $page.variables.performedByOptionsADP.data = byOptions;
        $page.variables.oldValueOptionsADP.data    = oldOptions;
        $page.variables.newValueOptionsADP.data    = newOptions;

      } catch (err) {
        console.error('[loadAuditPageChain] Error:', err);
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadAuditPageChain;
});
