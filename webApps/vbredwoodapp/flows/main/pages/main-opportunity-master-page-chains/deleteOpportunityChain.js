/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteOpportunityChain extends ActionChain {

    async run(context, { opportunityId } = {}) {
      const { $page } = context;

      if (!opportunityId) return;

      var actor = (context.$application && context.$application.variables &&
                   context.$application.variables.currentEmail) || 'VBCS_USER';
      var opportunityRow = ($page.variables.allOpportunities || []).find(function(o){ return o.opportunity_id === opportunityId; });
      var opportunityLabel = opportunityRow ? opportunityRow.opportunity_name : String(opportunityId);

      try {
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_masters/deleteOpportunity',
          uriParams: { opportunity_id: opportunityId }
        });

        if (resp.ok || resp.status === 200) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Opportunity Deleted',
            message: 'Opportunity deleted successfully.',
            type: 'confirmation', displayMode: 'transient'
          });

          try {
            await Actions.callRest(context, {
              endpoint: 'oc_masters/createCustomerAudit',
              body: {
                entityType:  'Opportunity',
                entityId:    opportunityId,
                entityName:  opportunityLabel,
                action:      'Deleted',
                oldValue:    opportunityRow ? 'Name: ' + opportunityRow.opportunity_name + ' | Status: ' + opportunityRow.status + ' | Start: ' + opportunityRow.opportunity_start_date + ' | End: ' + opportunityRow.opportunity_end_date : null,
                newValue:    null,
                performedBy: actor
              }
            });
          } catch (e) { console.warn('[audit] Failed to log opportunity delete:', e); }

          await Actions.callChain(context, { chain: 'fetchOpportunitiesChain' });
        } else {
          var body = resp.body || {};
          var msg  = body.error || body.message || 'HTTP ' + resp.status;
          if (resp.status === 409) {
            msg = body.error || 'Cannot delete: opportunity is linked to rate cards or estimations.';
          }
          await Actions.fireNotificationEvent(context, {
            summary: 'Delete Failed',
            message: msg,
            type: 'error', displayMode: 'transient'
          });
        }
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to delete opportunity.',
          type: 'error', displayMode: 'transient'
        });
      } finally {
        $page.variables.pendingDeleteOpportunityId   = null;
        $page.variables.pendingDeleteOpportunityName = '';
      }
    }
  }

  return deleteOpportunityChain;
});
