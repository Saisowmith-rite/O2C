/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddRoleDialogChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.editingRoleId = null;
      $page.variables.newRoleRecord = {
        role_code: '',
        role_name: '',
        grade: '',
        skill_complexity: '',
        skills: ''
      };

      document.getElementById('addCorpRoleDialog').open();
    }
  }

  return openAddRoleDialogChain;
});
