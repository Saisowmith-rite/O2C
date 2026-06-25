/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Creates (POST) or updates (PUT) a project via ORDS (oc.accrual). Client and
   * opportunity names resolve to ids via the maps built in loadProjLovsChain;
   * project_number is generated server-side on insert. Reloads the grid on save.
   */
  class saveProjectChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';
      var rec = $page.variables.newProjectRecord || {};
      var editId = $page.variables.editingProjectId;

      if (!rec.client || !rec.opportunity || !rec.contract_id || !rec.project_name || !rec.start_date || !rec.end_date) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Client, Opportunity, Contract ID, Project Name, Start Date and End Date are required.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }
      if (String(rec.end_date).substring(0, 10) < String(rec.start_date).substring(0, 10)) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Project End Date must be on or after the Project Start Date.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var customerId = ($page.variables.projClientMap || {})[rec.client];
      var opportunityId = ($page.variables.projOppMap || {})[rec.opportunity];
      if (customerId == null) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Please select a valid Client.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var body = {
        projectName: rec.project_name,
        customerId: customerId,
        opportunityId: opportunityId != null ? opportunityId : null,
        orderId: rec.order_id || null,
        contractId: rec.contract_id,
        revenueModel: rec.revenue_model || 'T&M',
        currencyCode: rec.currency || null,
        projectStartDate: String(rec.start_date).substring(0, 10),
        projectEndDate: String(rec.end_date).substring(0, 10)
      };

      try {
        var resp;
        if (editId) {
          var rows = $page.variables.allProjects || [];
          var match = rows.find(function (p) { return p.project_id === editId; });
          if (!match || !match.project_pk) throw new Error('Could not resolve the project to update.');
          body.updatedBy = actor;
          resp = await Actions.callRest(context, {
            endpoint: 'oc_accrual/updateProject',
            uriParams: { id: match.project_pk }, body: body
          });
        } else {
          body.createdBy = actor;
          resp = await Actions.callRest(context, {
            endpoint: 'oc_accrual/createProject', body: body
          });
        }
        if (!resp.ok) {
          throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        }

        document.getElementById('projectDialog').close();
        $page.variables.editingProjectId = null;
        await Actions.callChain(context, { chain: 'loadProjectsChain' });

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: editId
            ? 'Project "' + rec.project_name + '" updated.'
            : 'Project "' + rec.project_name + '" created.',
          type: 'confirmation', displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Save Failed', message: err.message || 'Failed to save project.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return saveProjectChain;
});
