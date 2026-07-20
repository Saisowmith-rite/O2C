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
      var d10 = function (v) { return v ? String(v).substring(0, 10) : null; };
      var startDate = d10(rec.opportunity_start_date);
      var endDate   = d10(rec.opportunity_end_date);

      // Required fields — inline via the dialog's oj-validation-group.
      if (!$page.functions.checkValidationGroup('oppTracker')) {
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
      var oldRow = editId ? allOpps.find(function(o){ return o.opportunity_id === editId; }) : null;

      try {
        if (editId) {
          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/updateOpportunity',
            uriParams: { opportunity_id: editId },
            body: {
              opportunityName: oppName,
              clientId:        clientId,
              status:          status,
              opportunityStartDate: startDate,
              opportunityEndDate:   endDate,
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
              opportunityStartDate: startDate,
              opportunityEndDate:   endDate,
              createdBy:       actor
            }
          });
          if (!createResp.ok) {
            throw new Error((createResp.body && (createResp.body.error || createResp.body.message)) || 'HTTP ' + createResp.status);
          }
        }

        $page.variables.newOppRecord = { opportunity_name: '', client_id: null, status: 'Open', opportunity_start_date: '', opportunity_end_date: '' };
        $page.variables.editingOpportunityId = null;
        document.getElementById('addOpportunityDialog').close();

        await Actions.fireNotificationEvent(context, {
          summary: editId ? 'Opportunity Updated' : 'Opportunity Created',
          message: editId
            ? 'Opportunity "' + oppName + '" updated successfully.'
            : 'Opportunity "' + oppName + '" created successfully.',
          type: 'confirmation', displayMode: 'transient'
        });

        try {
          await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerAudit',
            body: {
              entityType:  'Opportunity',
              entityId:    editId || (createResp && createResp.body && (createResp.body.opportunityId || createResp.body.opportunity_id)) || 0,
              entityName:  oppName,
              action:      editId ? 'Updated' : 'Created',
              oldValue:    oldRow ? 'Name: ' + oldRow.opportunity_name + ' | Status: ' + oldRow.status + ' | Start: ' + oldRow.opportunity_start_date + ' | End: ' + oldRow.opportunity_end_date : null,
              newValue:    'Name: ' + oppName + ' | Status: ' + status + ' | Start: ' + startDate + ' | End: ' + endDate,
              performedBy: actor
            }
          });
        } catch (e) { console.warn('[audit] Failed to log opportunity save:', e); }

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
