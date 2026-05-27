/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainRcAdditionalInfoPage {

    getDateConverter(format) {
      var fmt = format || 'DD-MMM-YYYY';
      var patternMap = {
        'MM/DD/YYYY':  'MM/dd/yyyy',
        'DD/MM/YYYY':  'dd/MM/yyyy',
        'YYYY-MM-DD':  'yyyy-MM-dd',
        'DD-MMM-YYYY': 'dd-MMM-yyyy'
      };
      return { type: 'date', options: { pattern: patternMap[fmt] || 'dd-MMM-yyyy' } };
    }

  }

  return MainRcAdditionalInfoPage;
});
