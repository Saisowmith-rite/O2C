/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainRevenueEstimationGiPage {

    /* Update a single field+year slot in the gi_values object and return the new object. */
    setGiValue(current, field, yearIdx, value) {
      var v = JSON.parse(JSON.stringify(current || {}));
      if (!Array.isArray(v[field])) v[field] = [0, 0, 0, 0, 0, 0];
      v[field][yearIdx] = (value != null && !isNaN(value)) ? Number(value) : 0;
      return v;
    }

    /* Read a value from gi_values safely. */
    getGiValue(current, field, yearIdx) {
      if (!current || !current[field]) return 0;
      return current[field][yearIdx] || 0;
    }
  }

  return MainRevenueEstimationGiPage;
});
