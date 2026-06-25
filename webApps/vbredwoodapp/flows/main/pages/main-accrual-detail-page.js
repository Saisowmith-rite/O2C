/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainAccrualDetailPage {}

  MainAccrualDetailPage.prototype.fmtMoney = function (sym, num) {
    var n = Number(num) || 0;
    return (sym || '') + n.toLocaleString('en-US');
  };

  return MainAccrualDetailPage;
});
