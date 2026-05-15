/* Copyright (c) 2025, Oracle and/or its affiliates */

define([
  'vb/action/actionChain',
  'vb/action/actions',
  'vb/action/actionUtils',
], (
  ActionChain,
  Actions,
) => {
  'use strict';

  class showNotificationMessage extends ActionChain {

    async run(context, { event }) {
      const { $page } = context;

      var type    = (event.type === 'error') ? 'error' : (event.type === 'warning') ? 'warning' : 'success';
      var timeout = (type === 'success') ? 2500 : 5000;

      $page.variables.ocToastType    = type;
      $page.variables.ocToastMessage = event.message || event.summary || '';
      $page.variables.ocToastVisible = true;

      setTimeout(function() {
        $page.variables.ocToastVisible = false;
      }, timeout);
    }
  }

  return showNotificationMessage;
});
