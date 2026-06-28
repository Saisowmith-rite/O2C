/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToNewRateCardChain extends ActionChain {

    async run(context) {
      try { sessionStorage.removeItem('rcDetailDraft');       } catch (e) { /* no-op */ }
      try { sessionStorage.removeItem('rcUomBillableDraft');  } catch (e) { /* no-op */ }
      try { sessionStorage.removeItem('rcReturnEstimation');  } catch (e) { /* no-op */ }
      await Actions.navigateToPage(context, {
        page: 'main-rc-detail'
      });
    }
  }

  return navigateToNewRateCardChain;
});
