--==============================================================
-- 25_reset_password.sql
-- Adds POST /oc/auth/reset-password endpoint
-- Depends on: 17, 18
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/1] POST /oc/auth/reset-password
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'reset-password');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth',
    p_pattern     => 'reset-password',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source      => '
DECLARE
  v_uid   NUMBER       := :user_id;
  v_tok   VARCHAR2(64);
  v_email VARCHAR2(255);
BEGIN
  BEGIN
    SELECT email INTO v_email
      FROM oc_users
     WHERE user_id = v_uid AND status = ''Active'';
  EXCEPTION WHEN NO_DATA_FOUND THEN
    OWA_UTIL.STATUS_LINE(400, ''Bad Request'');
    HTP.P(''{"error":"User not found or not Active"}''); RETURN;
  END;

  -- Invalidate any existing unused tokens for this user
  UPDATE oc_invites SET used = ''Y''
   WHERE user_id = v_uid AND used = ''N'';

  -- Generate a new reset token (24h expiry)
  v_tok := RAWTOHEX(DBMS_CRYPTO.RANDOMBYTES(32));
  INSERT INTO oc_invites (user_id, invite_token, expires_on)
    VALUES (v_uid, v_tok, SYSTIMESTAMP + INTERVAL ''24'' HOUR);

  -- Clear password so user must set a new one via the token
  UPDATE oc_users SET password_hash = NULL WHERE user_id = v_uid;

  COMMIT;
  HTP.P(''{"status":"reset","inviteToken":"'' || v_tok || ''","email":"'' || v_email || ''"}'');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  OWA_UTIL.STATUS_LINE(500, ''Internal Server Error'');
  HTP.P(''{"error":"'' || REPLACE(SQLERRM, ''"'', ''\\"'') || ''"}'');
END;'
  );
  DBMS_OUTPUT.PUT_LINE('POST /oc/auth/reset-password handler created.');
  COMMIT;
END;
/

PROMPT >> 25_reset_password.sql complete.
