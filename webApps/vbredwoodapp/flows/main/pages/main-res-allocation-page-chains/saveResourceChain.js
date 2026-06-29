/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  function num(v) {
    if (v === null || v === undefined || v === '') return null;
    var n = parseFloat(String(v).replace(/[^0-9.\-]/g, ''));
    return isNaN(n) ? null : n;
  }

  /**
   * Creates (POST) or updates (PUT) a resource allocation via ORDS. Country name
   * is resolved to country_id via raCountryMap; client role is sent as a name
   * (client_role_id stays null for free-text roles). Reloads the grid on success.
   */
  class saveResourceChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';
      var rec = $page.variables.newResourceRecord || {};
      var editId = $page.variables.editingResId;

      // Required fields — inline via the dialog's oj-validation-group.
      if (!$page.functions.checkValidationGroup('resTracker')) {
        return;
      }
      var allocStart = String(rec.alloc_start).substring(0, 10);
      var allocEnd   = String(rec.alloc_end).substring(0, 10);
      if (allocEnd < allocStart) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Allocation End Date must be on or after the Allocation Start Date.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }
      // Allocation dates must fall within the project dates.
      var projStart = String($page.variables.ra_start || '').substring(0, 10);
      var projEnd   = String($page.variables.ra_end   || '').substring(0, 10);
      if ((projStart && allocStart < projStart) || (projEnd && allocEnd > projEnd)) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Allocation dates must be within the project dates (' + projStart + ' to ' + projEnd + ').',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var countryId = ($page.variables.raCountryMap || {})[rec.country];
      if (countryId == null) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Please select a valid Country.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var emp = ($page.variables.EMP_MASTER || {})[rec.emp_name] || {};
      var body = {
        employeeName: rec.emp_name,
        employeeId: rec.emp_id || emp.emp_id || '',
        orgDesignation: emp.org_desig || '',
        allocationStart: String(rec.alloc_start).substring(0, 10),
        allocationEnd: String(rec.alloc_end).substring(0, 10),
        billingStatus: rec.billing || 'Billable',
        resourceType: rec.res_type || 'Employee',
        countryId: countryId,
        clientRoleName: rec.client_role,
        grade: rec.grade || null,
        corpCostPerHr: num(rec.corp_cost),
        billRatePerHr: num(rec.bill_rate),
        billableHrsPerDay: num(rec.hrs_day) || 8,
        allocationPct: num(rec.alloc_pct) != null ? num(rec.alloc_pct) : 100
      };

      try {
        var resp;
        if (editId) {
          var rows = $page.variables.resourcesADP.data || [];
          var match = rows.find(function (r) { return r.res_id === editId; });
          if (!match || !match.alloc_pk) throw new Error('Could not resolve the allocation to update.');
          body.updatedBy = actor;
          resp = await Actions.callRest(context, {
            endpoint: 'oc_accrual/updateResource',
            uriParams: { id: match.alloc_pk }, body: body
          });
        } else {
          body.createdBy = actor;
          resp = await Actions.callRest(context, {
            endpoint: 'oc_accrual/addProjectResource',
            uriParams: { id: $page.variables.ra_projPk }, body: body
          });
        }
        if (!resp.ok) {
          throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        }

        document.getElementById('resourceDialog').close();
        $page.variables.editingResId = null;
        await Actions.callChain(context, { chain: 'raSelectProjectChain' });

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: editId ? 'Resource updated.' : 'Resource "' + rec.emp_name + '" added.',
          type: 'confirmation', displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Save Failed', message: err.message || 'Failed to save resource.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return saveResourceChain;
});
