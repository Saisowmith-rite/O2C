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

      // Required fields — inline via the dialog's oj-validation-group.
      if (!$page.functions.checkValidationGroup('projTracker')) {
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

      // Order ID is generated once per opportunity (CUSTOMER_CODE + DDMMYYYY + NNN,
      // sequence reset per customer per day) and tagged to the opportunity. Generate
      // it on first project save if the opportunity doesn't already carry one.
      var orderId = rec.order_id || '';
      if (!orderId && opportunityId != null) {
        try {
          var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';
          var ordResp = await fetch(ORDS_BASE + '/oc/masters/opportunities/' + opportunityId + '/order-id', {
            method: 'POST', credentials: 'include',
            headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
            body: '{}'
          });
          if (ordResp.ok) {
            var ordJson = await ordResp.json();
            if (ordJson && ordJson.order_id) {
              orderId = ordJson.order_id;
              // Reflect it locally so the dialog/maps show it without a full reload.
              $page.variables.newProjectRecord = Object.assign({}, rec, { order_id: orderId });
              if ($page.variables.projOppOrderMap) {
                $page.variables.projOppOrderMap[rec.opportunity] = orderId;
              }
            }
          }
        } catch (e) { /* non-fatal — project still saves, Order ID can be backfilled */ }
      }

      var body = {
        projectName: rec.project_name,
        customerId: customerId,
        opportunityId: opportunityId != null ? opportunityId : null,
        orderId: orderId || null,
        contractId: rec.contract_id,
        revenueModel: rec.revenue_model || 'Labor / T&M',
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

        try {
          await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerAudit',
            body: {
              entityType:  'Project',
              entityId:    editId ? (match && match.project_pk) : (resp && resp.body && (resp.body.projectId || resp.body.project_id || resp.body.id)) || 0,
              entityName:  rec.project_name,
              action:      editId ? 'Updated' : 'Created',
              oldValue:    (editId && match) ? 'Name: ' + match.project_name + ' | Model: ' + match.revenue_model + ' | Start: ' + match.start_date + ' | End: ' + match.end_date : null,
              newValue:    'Name: ' + rec.project_name + ' | Model: ' + (rec.revenue_model || 'Labor / T&M') + ' | Start: ' + String(rec.start_date).substring(0, 10) + ' | End: ' + String(rec.end_date).substring(0, 10),
              performedBy: actor
            }
          });
        } catch (e) { console.warn('[audit] Failed to log project save:', e); }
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
