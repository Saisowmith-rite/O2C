/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class applyAuditFiltersChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var all         = $page.variables.allAuditLogs || [];
      var entityType  = $page.variables.filterEntityType;
      var action      = $page.variables.filterAction;
      var performedBy = $page.variables.filterPerformedBy;
      var dateFrom    = $page.variables.filterDateFrom;
      var dateTo      = $page.variables.filterDateTo;

      var filtered = all.filter(function(r) {
        if (entityType  && r.entity_type  !== entityType)  return false;
        if (action      && r.action       !== action)      return false;
        if (performedBy && r.performed_by !== performedBy) return false;
        if (dateFrom && r.action_timestamp && r.action_timestamp < dateFrom) return false;
        if (dateTo   && r.action_timestamp && r.action_timestamp.substring(0, 10) > dateTo) return false;
        return true;
      });

      $page.variables.auditLogsADP.data = filtered;
    }
  }

  return applyAuditFiltersChain;
});
