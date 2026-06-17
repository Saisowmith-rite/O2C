/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class onRoleChangedChain extends ActionChain {

    async run(context, { event } = {}) {
      const { $page } = context;

      var roleId = event && event.detail && event.detail.value;
      if (!roleId) {
        $page.variables.derivedGrade = '';
        return;
      }

      var rolesMap = $page.variables.corpRolesMap || {};
      var roleInfo = rolesMap[roleId];
      $page.variables.derivedGrade = roleInfo ? (roleInfo.grade || '') : '';
    }
  }

  return onRoleChangedChain;
});
