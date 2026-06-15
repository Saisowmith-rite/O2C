/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class updateCostTypeOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var cat = $page.variables.newOcr_category;

      var costTypeMap = {
        'Other Cost - Labor':   ['Shift Allowance'],
        'Other Cost Non-Labor': ['Software - Trade', 'Third Party Tools', 'Hardware Purchases', 'Communication', 'Services - Passthrough', 'Cost of Capital', 'Others - Opex'],
        'Other Revenue':        ['Software - Trade', 'Third Party Tools', 'Hardware Purchases', 'Communication', 'Services - Passthrough', 'Cost of Capital', 'Others - Opex', 'Shift Allowance', 'Transition Revenue']
      };

      var types = (cat && costTypeMap[cat]) ? costTypeMap[cat] : [];
      var newData = types.map(function(t) { return { value: t, label: t }; });

      $page.variables.costTypeOptions.data = newData;

      var current = $page.variables.newOcr_costType;
      if (current && !newData.some(function(o) { return o.value === current; })) {
        $page.variables.newOcr_costType = null;
      }
    }
  }

  return updateCostTypeOptionsChain;
});
