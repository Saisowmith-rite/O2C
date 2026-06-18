/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class initInlineLinesChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      // Restore any previously entered form data (saved before navigating to
      // the Calculation Lines Details page) so the form survives the round-trip.
      const saved = $application.variables.volumeCalcState;
      if (saved) {
        if (saved.revenueModel !== undefined)    { $page.variables.calcHeader_revenueModel    = saved.revenueModel; }
        if (saved.clientName !== undefined)       { $page.variables.calcHeader_clientName      = saved.clientName; }
        if (saved.opportunityName !== undefined)  { $page.variables.calcHeader_opportunityName = saved.opportunityName; }
        if (saved.currency !== undefined)         { $page.variables.calcHeader_currency        = saved.currency; }
        if (saved.contractNumber !== undefined)   { $page.variables.calcHeader_contractNumber  = saved.contractNumber; }
        if (saved.projectNumber !== undefined)    { $page.variables.calcHeader_projectNumber   = saved.projectNumber; }
        if (saved.transitionEndDate !== undefined){ $page.variables.period_transitionEndDate   = saved.transitionEndDate; }
        if (saved.linesArray)                     { $page.variables.linesArray                 = saved.linesArray; }
        // Restore the dates first — their onValueChanged rebuilds the month
        // options and period month count from the restored range.
        if (saved.startDate !== undefined)        { $page.variables.period_startDate           = saved.startDate; }
        if (saved.endDate !== undefined)          { $page.variables.period_endDate             = saved.endDate; }
        // Restore the selected Calculation Month(s) LAST, after the date-change
        // month rebuild has run, so it is not cleared by the in-range filter.
        if (saved.calcMonth !== undefined)        { $page.variables.calcMonth                  = saved.calcMonth; }
      }

      // Point the table's data provider at the SAME array the editable cells
      // write to ($variables.linesArray), so edits persist and the table
      // renders the same objects (shared identity).
      $page.variables.linesADP.data = $page.variables.linesArray;
    }
  }

  return initInlineLinesChain;
});
