/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveConversionFactorChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rec = $page.variables.newCFRecord;

      if (!rec.currency_from || !rec.currency_to) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Currency From and Currency To are required.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      if (rec.currency_from.trim().toUpperCase() === rec.currency_to.trim().toUpperCase()) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Currency From and Currency To cannot be the same.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      var mult = rec.multiplier_rate ? parseFloat(rec.multiplier_rate) : null;
      var div  = rec.divisor         ? parseFloat(rec.divisor)         : null;

      if (!mult && !div) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Enter either Multiplier Rate or Divisor — the other will be calculated automatically.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      if (mult && !div) { div  = parseFloat((1 / mult).toFixed(6)); }
      if (div  && !mult) { mult = parseFloat((1 / div).toFixed(6)); }

      rec = Object.assign({}, rec, { multiplier_rate: mult, divisor: div });

      var actor  = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';

      try {

        var editId = $page.variables.editingCFId;
        var oldCF  = editId ? ($page.variables.allConversionFactors || []).find(function(c) { return c.conversion_id === editId; }) : null;

        var existingResponse = await Actions.callRest(context, {
          endpoint: 'oc_masters/getConversionFactors'
        });

        if (!existingResponse.ok) {
          throw new Error('Failed to validate conversion factors.');
        }

        var existingRecords = existingResponse.body.items || [];

        var duplicateExists = existingRecords.some(function(item) {
          var itemId = item.conversion_id || item.conversionId;
          if (editId && itemId === editId) return false;

          var existingFrom = (item.currency_from || item.currencyFrom || '').trim().toUpperCase();
          var existingTo   = (item.currency_to   || item.currencyTo   || '').trim().toUpperCase();
          var existingDate = (item.effective_start_date || item.effectiveStartDate || '').substring(0, 10);
          var newDate      = (rec.effective_start_date || '').substring(0, 10);

          return (
            existingFrom === rec.currency_from.trim().toUpperCase() &&
            existingTo   === rec.currency_to.trim().toUpperCase()   &&
            existingDate === newDate
          );
        });

        if (duplicateExists) {

          await Actions.fireNotificationEvent(context, {
            summary: 'Validation',
            message: 'A conversion factor already exists for this currency pair and effective date.',
            type: 'warning',
            displayMode: 'transient'
          });

          return;
        }

        if (editId) {

          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/patchConversionFactor',
            uriParams: { conversion_id: editId },
            body: {
              currencyFrom: rec.currency_from,
              currencyTo: rec.currency_to,
              effectiveStartDate: (rec.effective_start_date || '').substring(0, 10) || null,
              multiplierRate: mult,
              divisor: div,
              updatedBy: 'VBCS_USER'
            }
          });

          if (!updateResp.ok) {
            throw new Error((updateResp.body && updateResp.body.error) || 'HTTP ' + updateResp.status);
          }

        } else {

          var response = await Actions.callRest(context, {
            endpoint: 'oc_masters/createConversionFactor',
            body: {
              currencyFrom: rec.currency_from,
              currencyTo: rec.currency_to,
              effectiveStartDate: (rec.effective_start_date || '').substring(0, 10) || null,
              multiplierRate: mult,
              divisor: div,
              createdBy: 'VBCS_USER'
            }
          });

          if (!response.ok) {
            throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
          }
        }

        $page.variables.newCFRecord = {
          currency_from: '',
          currency_to: '',
          effective_start_date: '',
          multiplier_rate: null,
          divisor: null
        };

        $page.variables.editingCFId = null;

        document.getElementById('addCFDialog').close();

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: editId
            ? 'Conversion factor updated successfully.'
            : 'Conversion factor created.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        try {
          await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerAudit',
            body: {
              entityType:  'Conversion Factor',
              entityId:    editId || 0,
              entityName:  rec.currency_from + ' → ' + rec.currency_to,
              action:      editId ? 'Updated' : 'Created',
              oldValue:    oldCF ? 'From: ' + oldCF.currency_from + ' | To: ' + oldCF.currency_to + ' | Rate: ' + oldCF.multiplier_rate : null,
              newValue:    'From: ' + rec.currency_from + ' | To: ' + rec.currency_to + ' | Rate: ' + mult + ' | Divisor: ' + div,
              performedBy: actor
            }
          });
        } catch (e) { console.warn('[audit] Failed to log conversion factor save:', e); }
        await Actions.callChain(context, {
          chain: 'fetchConversionFactorsChain'
        });

      } catch (err) {

        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to save conversion factor.',
          type: 'error',
          displayMode: 'transient'
        });

      }
    }
  }

  return saveConversionFactorChain;
});