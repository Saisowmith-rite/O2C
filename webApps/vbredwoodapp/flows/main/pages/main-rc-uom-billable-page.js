/* Copyright (c) 2026, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  class MainRcUomBillablePage {

    // Maximum billable hours allowed for a UOM period, based on the
    // physical number of hours the period can contain.
    //   Daily 24 | Weekly 168 | Fortnightly 336 | Monthly 744 | Yearly 8760
    // Returns undefined for unknown/empty UOM so no max is enforced.
    maxHoursForUom(uom) {
      switch (String(uom || '').toLowerCase()) {
        case 'daily':       return 24;
        case 'weekly':      return 168;
        case 'fortnightly': return 336;
        case 'monthly':     return 744;
        case 'yearly':      return 8760;
        default:            return undefined;
      }
    }

  }

  return MainRcUomBillablePage;
});
