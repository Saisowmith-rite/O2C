/* Copyright (c) 2025, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  var BASE_URL = 'https://ords-sit.rite.digital/ords/cleanserite';

  class MainUsersPage {

    async fetchUsers() {
      var resp = await fetch(BASE_URL + '/oc/auth/users');
      if (!resp.ok) throw new Error('Failed to load users');
      var data = await resp.json();
      return data.items || [];
    }

    async inviteUser(email, fullName, role) {
      var resp = await fetch(BASE_URL + '/oc/auth/users', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: email, full_name: fullName, role: role || 'PM' })
      });
      var data = await resp.json();
      if (!resp.ok) throw new Error(data.error || 'Failed to invite user');
      return data;
    }

    async updateUser(userId, updates) {
      var resp = await fetch(BASE_URL + '/oc/auth/users/' + userId, {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(Object.assign({ user_id: userId }, updates))
      });
      if (!resp.ok) {
        var errData = {};
        try { errData = await resp.json(); } catch(e) {}
        throw new Error(errData.error || 'HTTP ' + resp.status);
      }
      try { return await resp.json(); } catch(e) { return {}; }
    }

    async resendInvite(userId) {
      var resp = await fetch(BASE_URL + '/oc/auth/resend-invite', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ user_id: userId })
      });
      var data = await resp.json();
      if (!resp.ok) throw new Error(data.error || 'Failed to resend invite');
      return data;
    }

    formatDateTimeForDisplay(isoDateTimeStr, appDateFormat) {
      if (!isoDateTimeStr) return '';
      var d = new Date(isoDateTimeStr);
      if (isNaN(d.getTime())) return isoDateTimeStr;
      var day    = String(d.getDate()).padStart(2, '0');
      var month  = String(d.getMonth() + 1).padStart(2, '0');
      var year   = d.getFullYear();
      var months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
      var fmt = appDateFormat || 'MM/dd/yyyy';
      var datePart;
      if (fmt === 'dd/MM/yyyy')       datePart = day + '/' + month + '/' + year;
      else if (fmt === 'yyyy-MM-dd')  datePart = year + '-' + month + '-' + day;
      else if (fmt === 'dd-MMM-yyyy') datePart = day + '-' + months[d.getMonth()] + '-' + year;
      else                            datePart = month + '/' + day + '/' + year;
      return datePart + '  ' + d.toLocaleTimeString();
    }
  }

  return MainUsersPage;
});
