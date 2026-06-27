/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainResAllocationPage {}

  // Validate all editable fields inside an oj-validation-group; show inline messages if invalid.
  MainResAllocationPage.prototype.checkValidationGroup = function (trackerId) {
    var tracker = document.getElementById(trackerId);
    if (!tracker) return true;
    if (tracker.valid === 'valid') return true;
    tracker.showMessages();
    tracker.focusOn('@firstInvalidShown');
    return false;
  };

  const MONTHS = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

  // ISO (yyyy-mm-dd) -> display DD-Mon-YYYY
  MainResAllocationPage.prototype.fmtDate = function (iso) {
    if (!iso) return '';
    var s = String(iso).substring(0, 10);
    var p = s.split('-');
    if (p.length !== 3) return iso;
    var m = parseInt(p[1], 10);
    if (isNaN(m) || m < 1 || m > 12) return iso;
    return p[2] + '-' + MONTHS[m - 1] + '-' + p[0];
  };

  // display DD-Mon-YYYY -> ISO yyyy-mm-dd (for editing in oj-input-date)
  MainResAllocationPage.prototype.toIso = function (disp) {
    if (!disp) return '';
    var s = String(disp);
    if (/^\d{4}-\d{2}-\d{2}/.test(s)) return s.substring(0, 10);
    var p = s.split('-');
    if (p.length !== 3) return '';
    var mi = MONTHS.indexOf(p[1]);
    if (mi < 0) return '';
    return p[2] + '-' + ('0' + (mi + 1)).slice(-2) + '-' + ('0' + p[0]).slice(-2);
  };

  return MainResAllocationPage;
});
