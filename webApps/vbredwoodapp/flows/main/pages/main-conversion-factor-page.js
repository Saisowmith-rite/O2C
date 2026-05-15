/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['ojs/ojconverter-datetime'], (DateTimeConverter) => {
  'use strict';

  class MainConversionFactorPage {
    getDateConverter(appDateFormat) {
      return new DateTimeConverter.IntlDateTimeConverter({ pattern: appDateFormat || 'yyyy-MM-dd' });
    }

    getDateExample(appDateFormat) {
      if (appDateFormat === 'dd/MM/yyyy')  return 'e.g. 31/12/2026';
      if (appDateFormat === 'yyyy-MM-dd')  return 'e.g. 2026-12-31';
      if (appDateFormat === 'dd-MMM-yyyy') return 'e.g. 31-Dec-2026';
      return 'e.g. 12/31/2026';
    }

    formatDateForDisplay(isoDateStr, appDateFormat) {
      if (!isoDateStr) return '';
      var d = new Date(isoDateStr.split('T')[0] + 'T00:00:00');
      if (isNaN(d.getTime())) return isoDateStr;
      var day   = String(d.getDate()).padStart(2, '0');
      var month = String(d.getMonth() + 1).padStart(2, '0');
      var year  = d.getFullYear();
      var months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
      var fmt = appDateFormat || 'MM/dd/yyyy';
      if (fmt === 'dd/MM/yyyy')  return day + '/' + month + '/' + year;
      if (fmt === 'yyyy-MM-dd')  return year + '-' + month + '-' + day;
      if (fmt === 'dd-MMM-yyyy') return day + '-' + months[d.getMonth()] + '-' + year;
      return month + '/' + day + '/' + year;
    }
  }

  return MainConversionFactorPage;
});
