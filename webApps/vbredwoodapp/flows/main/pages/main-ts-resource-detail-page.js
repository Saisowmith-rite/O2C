/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainTsResourceDetailPage {}

  // Format a number as currency with a symbol and thousands separators.
  MainTsResourceDetailPage.prototype.fmtMoney = function (sym, num) {
    var n = Number(num) || 0;
    return (sym || '') + n.toLocaleString('en-US');
  };

  // Format an hours value with at most one decimal place.
  MainTsResourceDetailPage.prototype.fmtHrs = function (num) {
    var n = Number(num) || 0;
    return (Math.round(n * 10) / 10).toString();
  };

  return MainTsResourceDetailPage;
});
