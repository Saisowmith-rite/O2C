/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveCorpRoleChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rec = $page.variables.newRoleRecord;
      var roleCode = (rec.role_code || '').trim().toUpperCase();
      var roleName = (rec.role_name || '').trim();
      var grade    = (rec.grade    || '').trim();
      var skills   = (rec.skills   || '').trim();
      var editId   = $page.variables.editingRoleId;

      // Required fields — inline via the dialog's oj-validation-group.
      if (!$page.functions.checkValidationGroup('roleTracker')) {
        return;
      }

      var allRoles = $page.variables.allCorpRoles || [];

      if (!editId) {
        var codeDup = allRoles.find(function(r) {
          return r.role_code && r.role_code.toUpperCase() === roleCode;
        });
        if (codeDup) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Duplicate Role Code',
            message: 'Role Code "' + roleCode + '" already exists. Please use a unique code.',
            type: 'error', displayMode: 'transient'
          });
          return;
        }
      }

      var nameDup = allRoles.find(function(r) {
        return r.role_name && r.role_name.trim().toLowerCase() === roleName.toLowerCase() &&
               r.grade && r.grade.trim().toLowerCase() === grade.toLowerCase() &&
               (!editId || r.role_id !== editId);
      });
      if (nameDup) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Duplicate Role',
          message: 'A role with name "' + roleName + '" and grade "' + grade + '" already exists.',
          type: 'error', displayMode: 'transient'
        });
        return;
      }

      var actor = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
      var oldRow = editId ? allRoles.find(function(r) { return r.role_id === editId; }) : null;

      try {
        if (editId) {
          var updateResp = await Actions.callRest(context, {
            endpoint: 'oc_corp_master/updateCorpRole',
            uriParams: { role_id: editId },
            body: {
              roleName:        roleName,
              grade:           grade,
              skillComplexity: rec.skill_complexity || null,
              skills:          (rec.skills || '').trim() || null,
              updatedBy:       actor
            }
          });
          if (!updateResp.ok) {
            throw new Error((updateResp.body && (updateResp.body.error || updateResp.body.message)) || 'HTTP ' + updateResp.status);
          }
        } else {
          var createResp = await Actions.callRest(context, {
            endpoint: 'oc_corp_master/createCorpRole',
            body: {
              roleCode:        roleCode,
              roleName:        roleName,
              grade:           grade,
              skillComplexity: rec.skill_complexity || null,
              skills:          (rec.skills || '').trim() || null,
              createdBy:       actor
            }
          });
          if (!createResp.ok) {
            throw new Error((createResp.body && (createResp.body.error || createResp.body.message)) || 'HTTP ' + createResp.status);
          }
        }

        $page.variables.newRoleRecord = { role_code: '', role_name: '', grade: '', skill_complexity: '', skills: '' };
        $page.variables.editingRoleId = null;
        document.getElementById('addCorpRoleDialog').close();

        await Actions.fireNotificationEvent(context, {
          summary: editId ? 'Role Updated' : 'Role Created',
          message: editId
            ? 'Corporate role "' + roleName + '" updated successfully.'
            : 'Corporate role "' + roleName + '" (' + roleCode + ') created.',
          type: 'confirmation', displayMode: 'transient'
        });

        try {
          await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerAudit',
            body: {
              entityType:  'Role',
              entityId:    editId || (createResp && createResp.body && (createResp.body.roleId || createResp.body.role_id)) || 0,
              entityName:  roleName,
              action:      editId ? 'Updated' : 'Created',
              oldValue:    oldRow ? 'Name: ' + oldRow.role_name + ' | Grade: ' + oldRow.grade + ' | Skills: ' + oldRow.skills : null,
              newValue:    'Name: ' + roleName + ' | Grade: ' + grade + ' | Skills: ' + skills,
              performedBy: actor
            }
          });
        } catch (e) { console.warn('[audit] Failed to log role save:', e); }

        await Actions.callChain(context, { chain: 'fetchCorpRolesChain' });

      } catch (err) {
        var msg = err.message || 'Failed to save corporate role.';
        if (msg.includes('ORA-00001') || msg.includes('unique constraint')) {
          msg = 'A role with this code or name/grade combination already exists.';
        }
        await Actions.fireNotificationEvent(context, {
          summary: 'Save Failed',
          message: msg,
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return saveCorpRoleChain;
});
