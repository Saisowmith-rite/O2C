/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveCorpRateChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rec    = $page.variables.newRateRecord;
      var editId = $page.variables.editingRateId;
      var actor  = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';

      // Required fields — inline via the dialog's oj-validation-group.
      if (!$page.functions.checkValidationGroup('rateTracker')) {
        return;
      }
      if (!rec.cost_per_month || parseFloat(rec.cost_per_month) <= 0) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Required Field Missing',
          message: 'Please enter a valid Cost Rate / Month greater than zero.',
          type: 'error', displayMode: 'transient'
        });
        return;
      }
      if (!(rec.effective_start_date || '').trim()) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Required Field Missing',
          message: 'Please enter an Effective Start Date.',
          type: 'error', displayMode: 'transient'
        });
        return;
      }
      if (rec.effective_end_date && rec.effective_end_date <= rec.effective_start_date) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation Error',
          message: 'Effective End Date must be after Effective Start Date.',
          type: 'error', displayMode: 'transient'
        });
        return;
      }

      var payload = {
        roleId:               rec.role_id,
        countryId:            rec.country_id,
        currencyCode:         (rec.currency_code || '').trim().toUpperCase(),
        costPerMonth:         parseFloat(rec.cost_per_month),
        marginPct:            rec.margin_pct !== null && rec.margin_pct !== '' ? parseFloat(rec.margin_pct) : 0,
        effectiveStartDate:   rec.effective_start_date,
        effectiveEndDate:     (rec.effective_end_date || '').trim() || null
      };

      // On a 4xx the server returns a JSON error body (e.g. 409:
      // {"error":"A corp rate already exists …","existingRateId":94}). callRest may
      // hand that back as a parsed object OR a raw JSON string, so read it defensively
      // and surface the server's own message to the user instead of a bare "HTTP 409".
      var serverError = function(resp) {
        var b = resp && resp.body;
        if (typeof b === 'string') { try { b = JSON.parse(b); } catch (e) { return { error: b }; } }
        return (b && typeof b === 'object') ? b : {};
      };

      try {
        if (editId) {
          payload.updatedBy = actor;
          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_corp_master/updateCorpRate',
            uriParams: { rate_id: editId },
            body: payload
          });
          if (!updateResp.ok) {
            var ue = serverError(updateResp);
            throw new Error(ue.error || ue.message || 'HTTP ' + updateResp.status);
          }
        } else {
          payload.createdBy = actor;
          var createResp = await Actions.callRest(context, {
            endpoint: 'oc_corp_master/createCorpRate',
            body: payload
          });
          if (!createResp.ok) {
            var ce = serverError(createResp);
            throw new Error(ce.error || ce.message || 'HTTP ' + createResp.status);
          }
        }

        $page.variables.editingRateId = null;
        $page.variables.derivedGrade = '';
        $page.variables.newRateRecord = {
          role_id: null, country_id: null, currency_code: '',
          cost_per_month: null, cost_per_hr: null,
          margin_pct: null, revenue_rate_per_hr: null,
          effective_start_date: '', effective_end_date: ''
        };
        document.getElementById('addCorpRateDialog').close();

        await Actions.fireNotificationEvent(context, {
          summary: editId ? 'Rate Updated' : 'Rate Created',
          message: editId ? 'Corporate rate updated successfully.' : 'Corporate rate created successfully.',
          type: 'confirmation', displayMode: 'transient'
        });

        try {
          var allCorpRates = $page.variables.allCorpRates || [];
          var oldRow = editId ? allCorpRates.find(function(r){ return r.rate_id === editId; }) : null;
          var rateLabel = editId
            ? (oldRow ? oldRow.role_name + ' (' + (oldRow.country_name || '') + ')' : String(editId))
            : (((payload.currencyCode || '') + ' ' + (payload.costPerMonth || '')).trim() || 'New rate');
          await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerAudit',
            body: {
              entityType:  'Rate',
              entityId:    editId || (createResp && createResp.body && (createResp.body.rateId || createResp.body.rate_id)) || 0,
              entityName:  rateLabel,
              action:      editId ? 'Updated' : 'Created',
              oldValue:    oldRow ? 'Cost/Month: ' + oldRow.cost_per_month + ' | Margin: ' + oldRow.margin_pct + '% | Start: ' + oldRow.effective_start_date + ' | End: ' + (oldRow.effective_end_date || '') : null,
              newValue:    'Cost/Month: ' + payload.costPerMonth + ' | Margin: ' + payload.marginPct + '% | Start: ' + payload.effectiveStartDate + ' | End: ' + (payload.effectiveEndDate || ''),
              performedBy: actor
            }
          });
        } catch (e) { console.warn('[audit] Failed to log rate save:', e); }

        await Actions.callChain(context, { chain: 'fetchCorpRatesChain' });

      } catch (err) {
        var msg = err.message || 'Failed to save corporate rate.';
        if (msg.includes('ORA-00001') || msg.includes('unique constraint')) {
          msg = 'A rate for this role, country, and start date combination already exists.';
        }
        await Actions.fireNotificationEvent(context, {
          summary: 'Save Failed',
          message: msg,
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return saveCorpRateChain;
});
