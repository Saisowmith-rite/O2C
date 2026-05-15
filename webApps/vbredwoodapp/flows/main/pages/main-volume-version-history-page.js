/* Copyright (c) 2025, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainVolumeVersionHistoryPage {
    formatDateForDisplay(isoDateStr, appDateFormat) {
      if (!isoDateStr) return '';
      var d = new Date(isoDateStr + 'T00:00:00');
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
    formatDateTimeForDisplay(isoDateTimeStr, appDateFormat) {
      if (!isoDateTimeStr) return '';
      var d = new Date(isoDateTimeStr);
      if (isNaN(d.getTime())) return isoDateTimeStr;
      return this.formatDateForDisplay(isoDateTimeStr.substring(0, 10), appDateFormat)
           + '  ' + d.toLocaleTimeString();
    }
  }

  return MainVolumeVersionHistoryPage;
});
