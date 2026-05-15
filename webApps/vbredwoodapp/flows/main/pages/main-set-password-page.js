/* Copyright (c) 2025, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  var BASE_URL = 'https://ords-sit.rite.digital/ords/cleanserite';

  var PageModule = {

    setPassword: async function (inviteToken, password) {
      var resp = await fetch(BASE_URL + '/oc/auth/set-password', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          invite_token: inviteToken,
          password: password
        })
      });
      var data = await resp.json();
      if (!resp.ok) throw new Error(data.error || 'Failed to set password');
      return data;
    }
  };

  return PageModule;
});
