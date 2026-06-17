/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteOpportunityChain extends ActionChain {

    async run(context, { opportunityId } = {}) {
      const { $page } = context;

      if (!opportunityId) return;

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
