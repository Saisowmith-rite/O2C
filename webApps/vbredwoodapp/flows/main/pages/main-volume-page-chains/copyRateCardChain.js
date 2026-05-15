/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class copyRateCardChain extends ActionChain {

    async run(context, { rateCardId } = {}) {
      const { $page, $application } = context;

      if (!rateCardId) return;

      try {

        const response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/copyRateCard',
          uriParams: { id: rateCardId },
          body: { actor: $application.variables.currentEmail || $application.variables.userName }
        });

let body = response.body;

// 🔥 Handle string response (very common in ORDS)
if (typeof body === 'string') {
  try {
    body = JSON.parse(body);
  } catch (e) {
    console.log('JSON parse failed');
  }
}

// 🔥 Extract ID safely
let newId = body?.rateCardId || body?.id || null;

const notifId = await Actions.fireNotificationEvent(context, {
  summary: 'Success',
  message: 'Rate card copied. New ID: ' + newId,
  type: 'confirmation',
  displayMode: 'transient',
  autoTimeout: 0,
});

// setTimeout(() => {
//   // Try all possible OJ notification close selectors
//   const selectors = [
//     'oj-message button',
//     'oj-messages button',
//     '.oj-message-close',
//     'oj-message .oj-button',
//     '[class*="message"] button',
//     'oj-message oj-button button',
//   ];

//   for (const sel of selectors) {
//     const btns = document.querySelectorAll(sel);
//     if (btns.length > 0) {
//       console.log('Found close button with selector:', sel, btns);
//       btns.forEach(btn => btn.click());
//       break;
//     }
//   }

//   // Also try shadow DOM pierce
//   const ojMessages = document.querySelector('oj-messages');
//   console.log('oj-messages element:', ojMessages);
//   if (ojMessages && ojMessages.shadowRoot) {
//     console.log('Shadow root HTML:', ojMessages.shadowRoot.innerHTML);
//     const shadowBtn = ojMessages.shadowRoot.querySelector('button');
//     if (shadowBtn) shadowBtn.click();
//   }

// }, 3000);




        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

      
        await Actions.callChain(context, { chain: 'loadRateCardsChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to copy rate card.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return copyRateCardChain;
});
