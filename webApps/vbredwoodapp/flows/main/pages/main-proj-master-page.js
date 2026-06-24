/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainProjMasterPage {}

  const MONTHS = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

  // Format an ISO date (yyyy-mm-dd) for display as DD-Mon-YYYY.
  MainProjMasterPage.prototype.fmtDate = function (iso) {
    if (!iso) return '—';
    var s = String(iso).substring(0, 10);
    var p = s.split('-');
    if (p.length !== 3) return iso;
    var y = p[0], m = parseInt(p[1], 10), d = p[2];
    if (isNaN(m) || m < 1 || m > 12) return iso;
    return d + '-' + MONTHS[m - 1] + '-' + y;
  };

  return MainProjMasterPage;
});
