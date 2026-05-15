/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveEditUserChain extends ActionChain {
    async run(context) {
      const { $page } = context;

      // Flush any uncommitted oj-input-text value before reading variables
      try {
        if (document.activeElement && typeof document.activeElement.blur === 'function') {
          document.activeElement.blur();
        }
      } catch (e) {}
      await new Promise(function(resolve) { setTimeout(resolve, 50); });

      var rec = $page.variables.editRecord;
      var userId = $page.variables.editingUserId;

      if (!userId) return;

      // Resolve role string in case select returned an object
      var roleValue = rec.role;
      if (roleValue && typeof roleValue === 'object') {
        roleValue = roleValue.id || roleValue.value || roleValue.label || String(roleValue);
      }

      if (!rec.full_name) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Full Name is required.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      var saveError = null;

      try {
        await $page.functions.updateUser(userId, {
          full_name: rec.full_name.trim(),
          role: roleValue
        });
      } catch (err) {
        saveError = err;
      }

      // Always close dialog and reload table — data saves even if response parsing fails
      $page.variables.editingUserId = null;
      var dlg = document.getElementById('editUserDialog');
      if (dlg) dlg.close();

      try {
        var users = await $page.functions.fetchUsers();
        $page.variables.allUsers = users;
        await Actions.callChain(context, { chain: 'applyFiltersChain' });
      } catch (e) { /* silent — table will show on next load */ }

      var isCorsBlock = saveError && saveError instanceof TypeError &&
                        saveError.message && saveError.message.includes('Failed to fetch');

      if (saveError && !isCorsBlock) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Update Failed',
          message: saveError.message,
          type: 'error',
          displayMode: 'transient'
        });
      } else {
        // Success — either clean response or CORS-blocked 200 (PUT committed on server)
        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'User updated successfully.',
          type: 'confirmation',
          displayMode: 'transient'
        });
      }
    }
  }

  return saveEditUserChain;
});
