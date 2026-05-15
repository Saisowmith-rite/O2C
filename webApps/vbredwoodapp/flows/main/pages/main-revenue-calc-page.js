/* Copyright (c) 2025, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainRevenueCalcPage {
    getDateExample(appDateFormat) {
      if (appDateFormat === 'dd/MM/yyyy')  return 'e.g. 31/12/2026';
      if (appDateFormat === 'yyyy-MM-dd')  return 'e.g. 2026-12-31';
      if (appDateFormat === 'dd-MMM-yyyy') return 'e.g. 31-Dec-2026';
      return 'e.g. 12/31/2026';
    }
  }

  return MainRevenueCalcPage;
});
