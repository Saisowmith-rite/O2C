/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveCorpRateChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rec    = $page.variables.newRateRecord;
      var editId = $page.variables.editingRateId;
      var actor  = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';

      if (!rec.role_id) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Required Field Missing',
          message: 'Please select a Role.',
          type: 'error', displayMode: 'transient'
        });
        return;
      }
      if (!rec.country_id) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Required Field Missing',
          message: 'Please select a Country.',
          type: 'error', displayMode: 'transient'
        });
        return;
      }
      if (!(rec.currency_code || '').trim()) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Required Field Missing',
          message: 'Please enter a Currency Code.',
          type: 'error', displayMode: 'transient'
        });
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

      try {
        if (editId) {
          payload.updatedBy = actor;
          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_corp_master/updateCorpRate',
            uriParams: { rate_id: editId },
            body: payload
          });
          if (!updateResp.ok) {
            throw new Error((updateResp.body && (updateResp.body.error || updateResp.body.message)) || 'HTTP ' + updateResp.status);
          }
        } else {
          payload.createdBy = actor;
          var createResp = await Actions.callRest(context, {
            endpoint: 'oc_corp_master/createCorpRate',
            body: payload
          });
          if (!createResp.ok) {
            throw new Error((createResp.body && (createResp.body.error || createResp.body.message)) || 'HTTP ' + createResp.status);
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
