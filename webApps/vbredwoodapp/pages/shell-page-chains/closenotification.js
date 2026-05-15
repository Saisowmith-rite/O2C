define([
  'vb/action/actionChain',
  'vb/action/actions',
  'vb/action/actionUtils',
], (
  ActionChain,
  Actions,
  ActionUtils
) => {
  'use strict';

  class closenotification extends ActionChain {

    /**
     * @param {Object} context
     */
  async run(context, { eventMessage = {} }) {
      const { $application, $flow, $page } = context;
 
      await Actions.fireDataProviderEvent(context, {
        target: $page.variables.messagesADP,
        remove: {
          keys: [eventMessage.id],
        },
      });
    }
  }

  return closenotification;
});
