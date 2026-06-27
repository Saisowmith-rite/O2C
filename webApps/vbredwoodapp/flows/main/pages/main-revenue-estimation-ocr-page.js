/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['ojs/ojcontext'], (Context) => {
  'use strict';

  class MainRevenueEstimationOcrPage {

    /* Validate all editable fields inside an oj-validation-group; show inline messages if invalid. */
    checkValidationGroup(trackerId) {
      const tracker = document.getElementById(trackerId);
      if (!tracker) return true;
      if (tracker.valid === 'valid') return true;
      tracker.showMessages();
      tracker.focusOn('@firstInvalidShown');
      return false;
    }
  }

  return MainRevenueEstimationOcrPage;
});
