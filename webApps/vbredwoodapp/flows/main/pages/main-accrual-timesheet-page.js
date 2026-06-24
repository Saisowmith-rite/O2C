/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainAccrualTimesheetPage {}

  // Format a number as currency with a symbol and thousands separators.
  MainAccrualTimesheetPage.prototype.fmtMoney = function (sym, num) {
    var n = Number(num) || 0;
    return (sym || '') + n.toLocaleString('en-US');
  };

  return MainAccrualTimesheetPage;
});
