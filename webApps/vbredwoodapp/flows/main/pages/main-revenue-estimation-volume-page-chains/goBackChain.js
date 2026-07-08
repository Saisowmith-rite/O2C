/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Header back arrow + detail-view Back button.
     From the month-wise detail view: rebuild the list rows and return to the list.
     From the list view: browser back. */
  class goBackChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      if ($page.variables.activeView === 'detail') {
        $page.variables.listRowsADP.data = $page.functions.buildListRows($page.variables.volLines, $page.variables.months);
        $page.variables.activeView = 'list';
      } else {
        window.history.back();
      }
    }
  }

  return goBackChain;
});
