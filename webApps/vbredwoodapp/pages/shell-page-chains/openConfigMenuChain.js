/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openConfigMenuChain extends ActionChain {

    async run(context, { event } = {}) {
      var launcher = document.getElementById('configLauncher');
      var menu = document.getElementById('configMenu');

      if (menu && launcher) {
        context.$application.variables.activeNav = 'configuration';

        menu.open(event, {
          launcher: launcher,
          position: {
            my: 'start top',
            at: 'end top',
            of: launcher
          }
        });
      }
    }
  }

  return openConfigMenuChain;
});
