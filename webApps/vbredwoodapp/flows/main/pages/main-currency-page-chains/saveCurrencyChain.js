/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveCurrencyChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rec = $page.variables.newCurrencyRecord;

      // Required fields — inline via the dialog's oj-validation-group.
      if (!$page.functions.checkValidationGroup('currencyTracker')) {
        return;
      }

      var editId     = $page.variables.editingCurrencyId;
      var actor      = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
      var oldCurrRow = editId ? ($page.variables.allCurrencies || []).find(function(c) { return c.currency_id === editId; }) : null;
      var existing   = ($page.variables.allCurrencies || []).filter(function(c) {
        return !editId || c.currency_id !== editId;
      });

      var countryTaken = existing.some(function(c) { return c.country_id === rec.country_id; });
      if (countryTaken) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Duplicate',
          message: 'A currency already exists for this country. Each country can only have one currency.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      try {
        if (editId) {
          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/patchCurrency',
            uriParams: { currency_id: editId },
            body: {
              countryId: rec.country_id,
              currencyCode: rec.currency_code,
              updatedBy: 'VBCS_USER'
            }
          });
          if (!updateResp.ok) {
            var b = updateResp.body;
            throw new Error((b && (b.error || b.message)) || 'HTTP ' + updateResp.status);
          }
        } else {
          var createResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/createCurrency',
            body: {
              countryId: rec.country_id,
              currencyCode: rec.currency_code,
              createdBy: 'VBCS_USER'
            }
          });
          if (!createResp.ok) {
            var b = createResp.body;
            throw new Error((b && (b.error || b.message)) || 'HTTP ' + createResp.status);
          }
        }

        // Capture audit values BEFORE the dialog record is reset below —
        // newCurrencyRecord is a live page variable, so reading rec.* after the
        // reset returns the cleared values (the audit POST then failed with 400
        // because entityName/newValue arrived empty).
        var auditCode    = (rec.currency_code || '').toUpperCase();
        var auditCountry = ($page.variables.countriesMap || {})[rec.country_id] || '';
        var auditId      = editId || (createResp && createResp.body && (createResp.body.currencyId || createResp.body.currency_id)) || 0;

        $page.variables.newCurrencyRecord = { country_id: null, currency_code: '' };
        $page.variables.editingCurrencyId = null;
        document.getElementById('addCurrencyDialog').close();

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: editId ? 'Currency updated successfully.' : 'Currency created.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        try {
          await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerAudit',
            body: {
              entityType:  'Currency',
              entityId:    auditId,
              // Currencies are identified by their country on the audit page —
              // pass the country name as the entity name (code as fallback).
              entityName:  auditCountry || auditCode,
              action:      editId ? 'Updated' : 'Created',
              oldValue:    oldCurrRow ? 'Code: ' + oldCurrRow.currency_code + (oldCurrRow.country_name ? ' | Country: ' + oldCurrRow.country_name : '') : null,
              newValue:    'Code: ' + auditCode + (auditCountry ? ' | Country: ' + auditCountry : ''),
              performedBy: actor
            }
          });
        } catch (e) { console.warn('[audit] Failed to log currency save:', e); }
        await Actions.callChain(context, { chain: 'fetchCurrenciesChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to save currency.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return saveCurrencyChain;
});
