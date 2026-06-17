/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveOpportunityChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rec    = $page.variables.newOppRecord;
      var oppName = (rec.opportunity_name || '').trim();
      var clientId = rec.client_id;
      var status   = rec.status || 'Open';
      var editId   = $page.variables.editingOpportunityId;

      if (!oppName) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Required Field Missing',
          message: 'Please enter an Opportunity Name before saving.',
          type: 'error', displayMode: 'transient'
        });
        return;
      }

      if (!clientId) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Required Field Missing',
          message: 'Please select a Client before saving.',
          type: 'error', displayMode: 'transient'
        });
        return;
      }

      // Duplicate name check (client-side)
      var allOpps = $page.variables.allOpportunities || [];
      var nameDup = allOpps.find(function(o) {
        return o.opportunity_name &&
               o.opportunity_name.trim().toLowerCase() === oppName.toLowerCase() &&
               (!editId || o.opportunity_id !== editId);
      });
      if (nameDup) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Duplicate Opportunity',
          message: 'An opportunity named "' + oppName + '" already exists.',
          type: 'error', displayMode: 'transient'
        });
        return;
      }

      var actor = (context.$application && context.$application.variables &&
                   context.$application.variables.currentEmail) || 'VBCS_USER';

      try {
        if (editId) {
          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/updateOpportunity',
            uriParams: { opportunity_id: editId },
            body: {
              opportunityName: oppName,
              clientId:        clientId,
              status:          status,
              updatedBy:       actor
            }
          });
          if (!updateResp.ok) {
            throw new Error((updateResp.body && (updateResp.body.error || updateResp.body.message)) || 'HTTP ' + updateResp.status);
          }
        } else {
          var createResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/createOpportunity',
            body: {
              opportunityName: oppName,
              clientId:        clientId,
              status:          status,
              createdBy:       actor
            }
          });
          if (!createResp.ok) {
            throw new Error((createResp.body && (createResp.body.error || createResp.body.message)) || 'HTTP ' + createResp.status);
          }
        }

        $page.variables.newOppRecord = { opportunity_name: '', client_id: null, status: 'Open' };
        $page.variables.editingOpportunityId = null;
        document.getElementById('addOpportunityDialog').close();

        await Actions.fireNotificationEvent(context, {
          summary: editId ? 'Opportunity Updated' : 'Opportunity Created',
          message: editId
            ? 'Opportunity "' + oppName + '" updated successfully.'
            : 'Opportunity "' + oppName + '" created successfully.',
          type: 'confirmation', displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'fetchOpportunitiesChain' });

      } catch (err) {
        var msg = err.message || 'Failed to save opportunity.';
        if (msg.toLowerCase().includes('already exists') || msg.includes('ORA-00001')) {
          msg = 'An opportunity with this name already exists.';
        }
        await Actions.fireNotificationEvent(context, {
          summary: 'Save Failed',
          message: msg,
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return saveOpportunityChain;
});
