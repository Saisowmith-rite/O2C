/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveCountryChain extends ActionChain {

    async run(context) {
      const { $page, $variables } = context;

      var continent   = $page.variables.newCountryRecord.continent;
      var countryName = $page.variables.newCountryRecord.country_name;
      var countryCode = $page.variables.newCountryRecord.country_code;

      if (!countryName || !countryName.trim() || !countryCode || !countryCode.trim()) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Country Name and Country Code are required.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      try {
        $variables.countryErrorMessage = '';
        var editId = $page.variables.editingCountryId;

        if (editId) {
          // var updateResp = await Actions.callRest(context, {
          //   endpoint: 'oc_masters/updateCountry',
          //   uriParams: { country_id: editId },
          //   body: {
          //     continent: continent ? continent.trim() : '',
          //     country_name: countryName.trim(),
          //     country_code: countryCode.trim().toUpperCase(),
          //     status: 'Active'
          //   }
          // });


                    var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/updateExistingCountry',
            uriParams: { country_id: editId },
            body: {
              continent: continent ? continent.trim() : '',
              countryName: countryName.trim(),
              countryCode: countryCode.trim().toUpperCase(),
              status: 'Active'
            }
          });

          if (!updateResp.ok) {
            throw new Error((updateResp.body && updateResp.body.error) || 'HTTP ' + updateResp.status);
          }
        } else {
          var response = await Actions.callRest(context, {
            endpoint: 'oc_masters/createCountry',
            body: {
              continent: continent ? continent.trim() : '',
              countryName: countryName.trim(),
              countryCode: countryCode.trim().toUpperCase(),
              status: 'Active',
              createdBy: 'VBCS_USER'
            }
          });

if (!response.ok) {

  let errorMessage = 'HTTP ' + response.status;

  if (response.body) {

    // Handle different response formats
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
  summary: 'Success',
  message: editId
    ? `Country "${countryName.trim()}" updated successfully for continent "${continent}".`
    : `Country "${countryName.trim()}" created successfully for continent "${continent}".`,
  type: 'confirmation',
  displayMode: 'transient'
});

        await Actions.callChain(context, { chain: 'fetchCountriesChain' });
      } catch (err) {
 let errorMessage = err.message || 'Failed to save country.';

  if (errorMessage.includes('ORA-00001')) {

    $page.variables.countryErrorMessage =
      `Country "${countryName.trim()}" already exists.`;

    return;
  }

  $page.variables.countryErrorMessage = errorMessage;
      }
    }
  }

  return saveCountryChain;
});
