/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class toggleCustomerStatusChain extends ActionChain {

    async run(context, { customerId, currentStatus } = {}) {
      const { $page } = context;

      if (!customerId) return;

      var newStatus = (currentStatus === 'Active') ? 'Inactive' : 'Active';
      var actor     = (context.$application && context.$application.variables &&
                       context.$application.variables.currentEmail) || 'VBCS_USER';

      // Resolve customer name for audit
      var customers    = $page.variables.allCustomers || [];
      var custRow      = customers.find(function(c) { return c.customer_id === customerId; });
      var customerName = custRow ? custRow.customer_name : String(customerId);

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_masters/patchCustomer',
          uriParams: { customer_id: customerId },
          body: { status: newStatus, updatedBy: actor }
        });

        if (!response.ok) throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);

        // Audit: Status Changed
        try {
          await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerAudit',
            body: {
              entityType:  'Customer',
              entityId:    customerId,
              entityName:  customerName,
              action:      'Status Changed',
              oldValue:    currentStatus,
              newValue:    newStatus,
              performedBy: actor
            }
          });
        } catch (e) { console.warn('[audit] Failed to log status toggle:', e); }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Customer status changed to ' + newStatus + '.',
          type: 'confirmation', displayMode: 'transient'
        });

        var customers = $page.variables.allCustomers || [];
        var idx = customers.findIndex(function(c) { return c.customer_id === customerId; });
        if (idx !== -1) { customers[idx].status = newStatus; }
        var updated = customers.slice();
        $page.variables.allCustomers = updated;
        $page.variables.customersADP.data = updated;
        await Actions.callChain(context, { chain: 'fetchCustomerAuditChain' });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error', message: err.message || 'Failed to toggle customer status.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return toggleCustomerStatusChain;
});
