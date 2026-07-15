/* Copyright (c) 2026, Oracle and/or its affiliates */
define(['ojs/ojcontext'], (Context) => {
  'use strict';
  class MainEstimationLiteDetailPage {

    // Validate an oj-validation-group by id; on invalid, reveal inline messages and
    // focus the first invalid field. Returns true when valid.
    checkValidationGroup(trackerId) {
      var tracker = document.getElementById(trackerId || 'tracker');
      if (!tracker) return true;
      if (tracker.valid === 'valid') return true;
      tracker.showMessages();
      Context.getPageContext().getBusyContext().whenReady().then(function () {
        tracker.focusOn('@firstInvalidShown');
      });
      return false;
    }
  }
  return MainEstimationLiteDetailPage;
});
