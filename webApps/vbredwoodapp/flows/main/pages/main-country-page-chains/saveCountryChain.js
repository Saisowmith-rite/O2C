/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveCountryChain extends ActionChain {

    async run(context) {
      const { $page, $variables } = context;

      var continent   = ($page.variables.newCountryRecord.continent || '').trim();
      var countryName = ($page.variables.newCountryRecord.country_name || '').trim();
      var countryCode = ($page.variables.newCountryRecord.country_code || '').trim();
      var editId      = $page.variables.editingCountryId;

      // ── Required fields ──────────────────────────────────────────────────
      if (!continent) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Required Field Missing',
          message: 'Please enter a Continent before saving.',
          type: 'error',
          displayMode: 'transient'
        });
        return;
      }

      if (!countryName) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Required Field Missing',
          message: 'Please enter a Country Name before saving.',
          type: 'error',
          displayMode: 'transient'
        });
        return;
      }

      if (!countryCode) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Required Field Missing',
          message: 'Please enter a Country Code before saving.',
          type: 'error',
          displayMode: 'transient'
        });
        return;
      }

      // ── Duplicate checks within the same continent (case-insensitive) ────
      var allCountries = $page.variables.allCountries || [];
      var continentLower = continent.toLowerCase();

      // Records in the same continent, excluding the row being edited
      var sameContinent = allCountries.filter(function(c) {
        return c.continent &&
               c.continent.trim().toLowerCase() === continentLower &&
               (!editId || c.country_id !== editId);
      });

      var nameDup = sameContinent.find(function(c) {
        return c.country_name &&
               c.country_name.trim().toLowerCase() === countryName.toLowerCase();
      });

      if (nameDup) {
        $page.variables.countryErrorMessage = '';
        await Actions.fireNotificationEvent(context, {
          summary: 'Duplicate Country Name',
          message: 'Country Name "' + countryName + '" already exists under continent "' + continent + '". Please use a unique name.',
          type: 'error',
          displayMode: 'transient'
        });
        return;
      }

      var codeDup = sameContinent.find(function(c) {
        return c.country_code &&
               c.country_code.trim().toLowerCase() === countryCode.toLowerCase();
      });

      if (codeDup) {
        $page.variables.countryErrorMessage = '';
        await Actions.fireNotificationEvent(context, {
          summary: 'Duplicate Country Code',
          message: 'Country Code "' + countryCode.toUpperCase() + '" already exists under continent "' + continent + '". Please use a unique code.',
          type: 'error',
          displayMode: 'transient'
        });
        return;
      }

      // ── Save ─────────────────────────────────────────────────────────────
      try {
        $page.variables.countryErrorMessage = '';
        var actor  = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
        var oldRow = editId ? allCountries.find(function(c) { return c.country_id === editId; }) : null;

        if (editId) {
          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/updateExistingCountry',
            uriParams: { country_id: editId },
            body: {
              continent:   continent,
              countryName: countryName,
              countryCode: countryCode.toUpperCase(),
              status:      'Active'
            }
          });

          if (!updateResp.ok) {
            throw new Error((updateResp.body && updateResp.body.error) || 'HTTP ' + updateResp.status);
          }
        } else {
          var response = await Actions.callRest(context, {
            endpoint: 'oc_masters/createCountry',
            body: {
              continent:   continent,
              countryName: countryName,
              countryCode: countryCode.toUpperCase(),
              status:      'Active',
              createdBy:   'VBCS_USER'
            }
          });

          if (!response.ok) {
            let errorMessage = 'HTTP ' + response.status;
            if (response.body) {
              errorMessage =
                response.body.error ||
                response.body.message ||
                (response.body.errors && response.body.errors[0] && response.body.errors[0].message) ||
                JSON.stringify(response.body);
            }
            throw new Error(errorMessage);
          }
        }

        document.getElementById('addCountryDialog').close();
        $page.variables.newCountryRecord = { continent: '', country_name: '', country_code: '' };
        $page.variables.editingCountryId = null;

        await Actions.fireNotificationEvent(context, {
          summary: editId ? 'Country Updated' : 'Country Added',
          message: editId
            ? 'Country "' + countryName + '" (' + countryCode.toUpperCase() + ') updated successfully under "' + continent + '".'
            : 'Country "' + countryName + '" (' + countryCode.toUpperCase() + ') added successfully under "' + continent + '".',
          type: 'confirmation',
          displayMode: 'transient'
        });

        try {
          await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerAudit',
            body: {
              entityType:  'Country',
              entityId:    editId || (response && response.body && (response.body.countryId || response.body.country_id)) || 0,
              entityName:  countryName,
              action:      editId ? 'Updated' : 'Created',
              oldValue:    oldRow ? 'Name: ' + oldRow.country_name + ' | Code: ' + oldRow.country_code + (oldRow.continent ? ' | Continent: ' + oldRow.continent : '') : null,
              newValue:    'Name: ' + countryName + ' | Code: ' + countryCode.toUpperCase() + ' | Continent: ' + continent,
              performedBy: actor
            }
          });
        } catch (e) { console.warn('[audit] Failed to log country save:', e); }

        await Actions.callChain(context, { chain: 'fetchCountriesChain' });

      } catch (err) {
        let errorMessage = err.message || 'Failed to save country.';

        if (errorMessage.includes('ORA-00001')) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Duplicate Entry',
            message: 'Country "' + countryName + '" with code "' + countryCode.toUpperCase() + '" already exists in the system.',
            type: 'error',
            displayMode: 'transient'
          });
          $page.variables.countryErrorMessage = 'Country "' + countryName + '" already exists.';
          return;
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Save Failed',
          message: 'Unable to save country. ' + errorMessage,
          type: 'error',
          displayMode: 'transient'
        });
        $page.variables.countryErrorMessage = errorMessage;
      }
    }
  }

  return saveCountryChain;
});
