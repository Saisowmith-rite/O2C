/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveRoleChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      if (!($page.variables.newRoleName || '').trim()) {
        $page.variables.dialogError = 'Role Name is required.';
        return;
      }
      if (!($page.variables.newRoleClientName || '').trim()) {
        $page.variables.dialogError = 'Client is required.';
        return;
      }
      if (!($page.variables.newRoleCountry || '').trim()) {
        $page.variables.dialogError = 'Country is required.';
        return;
      }

      $page.variables.dialogError = '';

      try {
        var payload = {
          role_name:   $page.variables.newRoleName.trim(),
          client_id:   $page.variables.newRoleClientId || $page.variables.clientId,
          client_name: $page.variables.newRoleClientName || '',
          band_grade:  $page.variables.newRoleBand  || '',
          country:     $page.variables.newRoleCountry,
          skill_tags:  $page.variables.newRoleSkillTags || '',
          status:      $page.variables.newRoleStatus || 'Active'
        };

        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/createRole',
          body: payload
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        document.getElementById('addRoleDialog').close();

        await Actions.callChain(context, { chain: 'loadRoleCatalogueChain' });

        await Actions.fireNotificationEvent(context, {
          summary: 'Role Added',
          message: 'Role "' + payload.role_name + '" added to the catalogue.',
          type: 'confirmation',
          displayMode: 'transient'
        });

      } catch (err) {
        $page.variables.dialogError = err.message || 'Failed to save role.';
      }
    }
  }

  return saveRoleChain;
});
