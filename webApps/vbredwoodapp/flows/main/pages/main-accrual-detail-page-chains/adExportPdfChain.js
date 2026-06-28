/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Export as PDF — opens the browser print dialog (the user chooses "Save as
   * PDF"). The page's @media print rules (redwood-overrides.css) hide the action
   * buttons and chrome so the accrual detail prints cleanly. The document title
   * is set so the suggested filename is meaningful, then restored.
   */
  class adExportPdfChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var prev = document.title;
      var name = $page.variables.ad_projName || 'Accrual';
      var month = $page.variables.ad_month || '';
      document.title = 'Accrual - ' + name + (month ? ' - ' + month : '');
      try {
        window.print();
      } finally {
        document.title = prev;
      }
    }
  }

  return adExportPdfChain;
});
