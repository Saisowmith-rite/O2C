/*******************************************************************************
 * 19_oc_email_invite.sql
 *
 * Adds email notifications to the invite flow:
 *   1. OC_EMAIL_CONFIG table — SMTP server settings
 *   2. OC_EMAIL_LOG table — audit trail for every email attempt
 *   3. Network ACL grant for outbound SMTP
 *   4. OC_SEND_EMAIL procedure (UTL_SMTP, supports plain / STARTTLS / SSL)
 *   5. OC_SEND_INVITE_EMAIL procedure (builds HTML invite email)
 *   6. Updated ORDS handlers — invite & resend-invite now send email
 *
 * ─────────────────────────────────────────────────────────────────────────
 *  SETUP REQUIRED — update the rows in OC_EMAIL_CONFIG:
 *
 *   ┌───────────────────────┬──────────────────────────────────────────────┐
 *   │ Gmail (App Password)  │ smtp_host  = smtp.gmail.com                 │
 *   │                       │ smtp_port  = 587                            │
 *   │                       │ smtp_user  = you@gmail.com                  │
 *   │                       │ smtp_pass  = <16-char app password>         │
 *   │                       │ smtp_tls   = STARTTLS                       │
 *   ├───────────────────────┼──────────────────────────────────────────────┤
 *   │ SendGrid SMTP         │ smtp_host  = smtp.sendgrid.net              │
 *   │                       │ smtp_port  = 587                            │
 *   │                       │ smtp_user  = apikey                         │
 *   │                       │ smtp_pass  = SG.xxxxxx (API key)            │
 *   │                       │ smtp_tls   = STARTTLS                       │
 *   ├───────────────────────┼──────────────────────────────────────────────┤
 *   │ Plain relay (no TLS)  │ smtp_host  = mail.internal.corp             │
 *   │                       │ smtp_port  = 25                             │
 *   │                       │ smtp_tls   = NONE                           │
 *   └───────────────────────┴──────────────────────────────────────────────┘
 *
 *   For TLS (STARTTLS or SSL), you must create an Oracle Wallet:
 *     mkdir -p /opt/oracle/wallet
 *     orapki wallet create -wallet /opt/oracle/wallet -pwd WalletPass123 -auto_login
 *     -- Add the SMTP server's CA certificate:
 *     orapki wallet add -wallet /opt/oracle/wallet -trusted_cert -cert smtp_ca.crt -pwd WalletPass123
 *     -- Then set wallet_path and wallet_password in OC_EMAIL_CONFIG
 *
 ******************************************************************************/


-- ═══════════════════════════════════════════════════════════════════════════
-- 1. EMAIL CONFIG TABLE
-- ═══════════════════════════════════════════════════════════════════════════

BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_email_config CASCADE CONSTRAINTS'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE TABLE oc_email_config (
  config_key    VARCHAR2(50)  PRIMARY KEY,
  config_value  VARCHAR2(500)
);

-- *** UPDATE THESE with your real SMTP settings ***
INSERT INTO oc_email_config VALUES ('smtp_host',        '');
INSERT INTO oc_email_config VALUES ('smtp_port',        '587');
INSERT INTO oc_email_config VALUES ('smtp_user',        '');
INSERT INTO oc_email_config VALUES ('smtp_pass',        '');
INSERT INTO oc_email_config VALUES ('smtp_tls',         'STARTTLS');
INSERT INTO oc_email_config VALUES ('wallet_path',      '');
INSERT INTO oc_email_config VALUES ('wallet_password',  '');
INSERT INTO oc_email_config VALUES ('sender_email',     'noreply@yourcompany.com');
INSERT INTO oc_email_config VALUES ('sender_name',      'Revenue Management');
INSERT INTO oc_email_config VALUES ('app_url',          '');
COMMIT;


-- ═══════════════════════════════════════════════════════════════════════════
-- 2. EMAIL LOG TABLE
-- ═══════════════════════════════════════════════════════════════════════════

BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_email_log CASCADE CONSTRAINTS'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE TABLE oc_email_log (
  email_id    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  to_email    VARCHAR2(255),
  to_name     VARCHAR2(255),
  subject     VARCHAR2(500),
  body_html   CLOB,
  status      VARCHAR2(20)  DEFAULT 'PENDING',
  error_msg   VARCHAR2(4000),
  created_on  TIMESTAMP     DEFAULT SYSTIMESTAMP
);


-- ═══════════════════════════════════════════════════════════════════════════
-- 3. NETWORK ACL — allow outbound TCP (required for UTL_SMTP)
-- ═══════════════════════════════════════════════════════════════════════════

BEGIN
  DBMS_NETWORK_ACL_ADMIN.APPEND_HOST_ACE(
    host => '*',
    ace  => xs$ace_type(
      privilege_list => xs$name_list('connect', 'resolve'),
      principal_name => USER,
      principal_type => xs_acl.ptype_db
    )
  );
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('ACL note: ' || SQLERRM);
END;
/


-- ═══════════════════════════════════════════════════════════════════════════
-- 4. HELPER — read a config value
-- ═══════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION oc_get_email_cfg(p_key VARCHAR2)
RETURN VARCHAR2
IS
  v_val VARCHAR2(500);
BEGIN
  SELECT config_value INTO v_val FROM oc_email_config WHERE config_key = p_key;
  RETURN v_val;
EXCEPTION WHEN NO_DATA_FOUND THEN RETURN NULL;
END;
/


-- ═══════════════════════════════════════════════════════════════════════════
-- 5. CORE EMAIL PROCEDURE — UTL_SMTP
--    Uses AUTONOMOUS_TRANSACTION so email log doesn't affect caller.
--    Never raises exceptions — failures are logged silently.
-- ═══════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE PROCEDURE oc_send_email(
  p_to_email    IN VARCHAR2,
  p_to_name     IN VARCHAR2,
  p_subject     IN VARCHAR2,
  p_body_html   IN CLOB
) IS
  PRAGMA AUTONOMOUS_TRANSACTION;

  v_smtp_host    VARCHAR2(500);
  v_smtp_port    NUMBER;
  v_smtp_user    VARCHAR2(500);
  v_smtp_pass    VARCHAR2(500);
  v_tls_mode     VARCHAR2(20);
  v_wallet_path  VARCHAR2(500);
  v_wallet_pw    VARCHAR2(500);
  v_sender       VARCHAR2(500);
  v_sender_name  VARCHAR2(500);
  v_conn         UTL_SMTP.CONNECTION;
  v_log_id       NUMBER;
  v_headers      VARCHAR2(4000);
  v_offset       NUMBER;
  v_chunk        NUMBER := 3000;
  v_len          NUMBER;
BEGIN
  -- Log the attempt
  INSERT INTO oc_email_log (to_email, to_name, subject, body_html, status)
  VALUES (p_to_email, p_to_name, p_subject, p_body_html, 'PENDING')
  RETURNING email_id INTO v_log_id;
  COMMIT;

  -- Read config
  v_smtp_host   := oc_get_email_cfg('smtp_host');
  v_smtp_port   := TO_NUMBER(NVL(oc_get_email_cfg('smtp_port'), '587'));
  v_smtp_user   := oc_get_email_cfg('smtp_user');
  v_smtp_pass   := oc_get_email_cfg('smtp_pass');
  v_tls_mode    := UPPER(NVL(oc_get_email_cfg('smtp_tls'), 'NONE'));
  v_wallet_path := oc_get_email_cfg('wallet_path');
  v_wallet_pw   := oc_get_email_cfg('wallet_password');
  v_sender      := NVL(oc_get_email_cfg('sender_email'), 'noreply@company.com');
  v_sender_name := NVL(oc_get_email_cfg('sender_name'), 'Revenue Management');

  -- If SMTP host is not configured, skip sending
  IF v_smtp_host IS NULL OR LENGTH(TRIM(v_smtp_host)) = 0 THEN
    UPDATE oc_email_log SET status = 'SKIPPED',
      error_msg = 'SMTP not configured (smtp_host is empty)' WHERE email_id = v_log_id;
    COMMIT;
    RETURN;
  END IF;

  -- Build MIME headers
  v_headers := 'From: "' || v_sender_name || '" <' || v_sender || '>' || UTL_TCP.CRLF
    || 'To: "' || p_to_name || '" <' || p_to_email || '>'               || UTL_TCP.CRLF
    || 'Subject: ' || p_subject                                          || UTL_TCP.CRLF
    || 'MIME-Version: 1.0'                                               || UTL_TCP.CRLF
    || 'Content-Type: text/html; charset=UTF-8'                          || UTL_TCP.CRLF
    || 'Content-Transfer-Encoding: 7bit'                                 || UTL_TCP.CRLF
    || UTL_TCP.CRLF;

  -- ── Open connection ──
  IF v_tls_mode = 'SSL' THEN
    -- Direct SSL (port 465)
    v_conn := UTL_SMTP.OPEN_CONNECTION(
      host                          => v_smtp_host,
      port                          => v_smtp_port,
      tx_timeout                    => 30,
      wallet_path                   => 'file:' || v_wallet_path,
      wallet_password               => v_wallet_pw,
      secure_connection_before_smtp => TRUE
    );
  ELSE
    -- Plain or STARTTLS
    v_conn := UTL_SMTP.OPEN_CONNECTION(v_smtp_host, v_smtp_port, 30);
  END IF;

  UTL_SMTP.EHLO(v_conn, v_smtp_host);

  -- ── STARTTLS upgrade (port 587) ──
  IF v_tls_mode = 'STARTTLS' THEN
    UTL_SMTP.STARTTLS(v_conn,
      wallet_path     => 'file:' || v_wallet_path,
      wallet_password => v_wallet_pw
    );
    UTL_SMTP.EHLO(v_conn, v_smtp_host);
  END IF;

  -- ── Authenticate ──
  IF v_smtp_user IS NOT NULL AND LENGTH(TRIM(v_smtp_user)) > 0 THEN
    UTL_SMTP.AUTH(v_conn, UTL_SMTP.ALL_SCHEMES, v_smtp_user, v_smtp_pass);
  END IF;

  -- ── Envelope ──
  UTL_SMTP.MAIL(v_conn, v_sender);
  UTL_SMTP.RCPT(v_conn, p_to_email);

  -- ── Data ──
  UTL_SMTP.OPEN_DATA(v_conn);
  UTL_SMTP.WRITE_RAW_DATA(v_conn, UTL_RAW.CAST_TO_RAW(v_headers));

  -- Write HTML body in chunks
  v_len := DBMS_LOB.GETLENGTH(p_body_html);
  v_offset := 1;
  WHILE v_offset <= v_len LOOP
    UTL_SMTP.WRITE_RAW_DATA(v_conn,
      UTL_RAW.CAST_TO_RAW(DBMS_LOB.SUBSTR(p_body_html, LEAST(v_chunk, v_len - v_offset + 1), v_offset))
    );
    v_offset := v_offset + v_chunk;
  END LOOP;

  UTL_SMTP.CLOSE_DATA(v_conn);
  UTL_SMTP.QUIT(v_conn);

  -- Mark as sent
  UPDATE oc_email_log SET status = 'SENT' WHERE email_id = v_log_id;
  COMMIT;

EXCEPTION
  WHEN OTHERS THEN
    BEGIN UTL_SMTP.QUIT(v_conn); EXCEPTION WHEN OTHERS THEN NULL; END;
    UPDATE oc_email_log SET status = 'FAILED', error_msg = SQLERRM WHERE email_id = v_log_id;
    COMMIT;
    -- Never raise — email failure must not block the invite
END;
/


-- ═══════════════════════════════════════════════════════════════════════════
-- 6. INVITE EMAIL WRAPPER — builds the HTML template and sends
-- ═══════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE PROCEDURE oc_send_invite_email(
  p_to_email     IN VARCHAR2,
  p_to_name      IN VARCHAR2,
  p_invite_token IN VARCHAR2
) IS
  v_body CLOB;
BEGIN
  v_body := q'[<!DOCTYPE html>
<html><head><meta charset="UTF-8"></head>
<body style="font-family:Arial,Helvetica,sans-serif;background:#f4f4f7;margin:0;padding:40px 0;">
<div style="max-width:520px;margin:0 auto;background:#ffffff;border-radius:12px;overflow:hidden;box-shadow:0 4px 12px rgba(0,0,0,0.08);">

  <div style="background:linear-gradient(135deg,#0f1b2d,#1e3a5f);padding:32px;text-align:center;">
    <h1 style="color:#ffffff;margin:0;font-size:22px;">Revenue Management</h1>
  </div>

  <div style="padding:32px;">
    <h2 style="color:#1e293b;margin:0 0 16px;">Welcome, ]' || REPLACE(p_to_name, '''', '&#39;') || q'[!</h2>

    <p style="color:#475569;font-size:15px;line-height:1.6;">
      You have been invited to join the <strong>Revenue Management</strong> platform.
      Use the invite token below to set your password and activate your account.
    </p>

    <div style="background:#f0fdf4;border:1px solid #86efac;border-radius:8px;padding:20px;margin:24px 0;text-align:center;">
      <p style="color:#475569;font-size:13px;margin:0 0 8px;">Your Invite Token</p>
      <p style="font-family:'Courier New',monospace;font-size:15px;font-weight:700;color:#0f1b2d;margin:0;word-break:break-all;letter-spacing:0.5px;">
        ]' || p_invite_token || q'[
      </p>
    </div>

    <p style="color:#475569;font-size:15px;line-height:1.6;">To activate your account:</p>
    <ol style="color:#475569;font-size:15px;line-height:2;">
      <li>Open the Revenue Management application</li>
      <li>Click <strong>&ldquo;Received an invite? Set your password&rdquo;</strong> on the login page</li>
      <li>Paste the token above and choose your password</li>
    </ol>

    <p style="color:#94a3b8;font-size:12px;margin-top:32px;border-top:1px solid #e2e8f0;padding-top:16px;">
      This invite expires in <strong>7 days</strong>. If you did not expect this email, please ignore it.
    </p>
  </div>

</div>
</body></html>]';

  oc_send_email(
    p_to_email  => p_to_email,
    p_to_name   => p_to_name,
    p_subject   => 'You''re invited to Revenue Management',
    p_body_html => v_body
  );

EXCEPTION
  WHEN OTHERS THEN NULL;   -- Never block the invite
END;
/


-- ═══════════════════════════════════════════════════════════════════════════
-- 7. REBUILD ORDS MODULE — oc.auth
--    (full rebuild; invite + resend handlers now call oc_send_invite_email)
-- ═══════════════════════════════════════════════════════════════════════════

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.auth'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name   => 'oc.auth',
    p_base_path     => '/oc/auth/',
    p_status        => 'PUBLISHED',
    p_items_per_page => 0
  );

  -- ═══════════ POST /oc/auth/login ═══════════
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'login');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'login', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => '
DECLARE
  v_uid   NUMBER; v_name VARCHAR2(200); v_role VARCHAR2(50);
  v_st    VARCHAR2(20); v_hash VARCHAR2(128); v_tok VARCHAR2(64);
  v_email VARCHAR2(255) := LOWER(:email);
  v_pw    VARCHAR2(255) := :password;
BEGIN
  BEGIN
    SELECT user_id, full_name, role, status, password_hash
      INTO v_uid, v_name, v_role, v_st, v_hash
      FROM oc_users WHERE LOWER(email) = v_email;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    OWA_UTIL.STATUS_LINE(401,''Unauthorized'');
    HTP.P(''{"error":"Invalid email or password"}''); RETURN;
  END;
  IF v_st = ''Invited'' THEN
    OWA_UTIL.STATUS_LINE(403,''Forbidden'');
    HTP.P(''{"error":"Please set your password first using the invite link."}''); RETURN;
  END IF;
  IF v_st != ''Active'' THEN
    OWA_UTIL.STATUS_LINE(403,''Forbidden'');
    HTP.P(''{"error":"Account is inactive. Contact admin."}''); RETURN;
  END IF;
  IF v_hash != oc_hash_password(v_email, v_pw) THEN
    OWA_UTIL.STATUS_LINE(401,''Unauthorized'');
    HTP.P(''{"error":"Invalid email or password"}''); RETURN;
  END IF;
  v_tok := RAWTOHEX(DBMS_CRYPTO.RANDOMBYTES(32));
  DELETE FROM oc_sessions WHERE user_id = v_uid AND expires_on < SYSTIMESTAMP;
  INSERT INTO oc_sessions (user_id, token, expires_on)
    VALUES (v_uid, v_tok, SYSTIMESTAMP + INTERVAL ''24'' HOUR);
  COMMIT;
  HTP.P(''{"token":"'' || v_tok || ''","userId":'' || v_uid
    || '',"fullName":"'' || v_name || ''","email":"'' || v_email
    || ''","role":"'' || v_role || ''"}'');
END;'
  );

  -- ═══════════ POST /oc/auth/logout ═══════════
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'logout');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'logout', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => '
BEGIN
  DELETE FROM oc_sessions WHERE token = :token; COMMIT;
  HTP.P(''{"status":"logged_out"}'');
END;'
  );

  -- ═══════════ GET /oc/auth/session ═══════════
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'session');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'session', p_method => 'GET',
    p_source_type => ORDS.source_type_plsql,
    p_source => '
DECLARE
  v_tok VARCHAR2(64) := :token;
  v_uid NUMBER; v_name VARCHAR2(200); v_email VARCHAR2(255); v_role VARCHAR2(50);
BEGIN
  BEGIN
    SELECT u.user_id, u.full_name, u.email, u.role
      INTO v_uid, v_name, v_email, v_role
      FROM oc_sessions s JOIN oc_users u ON u.user_id = s.user_id
     WHERE s.token = v_tok AND s.expires_on > SYSTIMESTAMP AND u.status = ''Active'';
  EXCEPTION WHEN NO_DATA_FOUND THEN
    OWA_UTIL.STATUS_LINE(401,''Unauthorized'');
    HTP.P(''{"error":"Session expired or invalid"}''); RETURN;
  END;
  HTP.P(''{"userId":'' || v_uid || '',"fullName":"'' || v_name
    || ''","email":"'' || v_email || ''","role":"'' || v_role || ''"}'');
END;'
  );

  -- ═══════════ GET /oc/auth/users ═══════════
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'users');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'users', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => 'SELECT user_id, email, full_name, role, status,
                        TO_CHAR(created_on,''YYYY-MM-DD HH24:MI:SS'') AS created_on
                   FROM oc_users ORDER BY user_id'
  );

  -- ═══════════ POST /oc/auth/users  (Invite user + SEND EMAIL) ═══════════
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'users', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => '
DECLARE
  v_email  VARCHAR2(255) := LOWER(:email);
  v_name   VARCHAR2(200) := :full_name;
  v_role   VARCHAR2(50)  := NVL(:role, ''PM'');
  v_exists NUMBER; v_uid NUMBER; v_tok VARCHAR2(64);
BEGIN
  SELECT COUNT(*) INTO v_exists FROM oc_users WHERE LOWER(email) = v_email;
  IF v_exists > 0 THEN
    OWA_UTIL.STATUS_LINE(409,''Conflict'');
    HTP.P(''{"error":"Email already registered"}''); RETURN;
  END IF;
  INSERT INTO oc_users (email, password_hash, full_name, role, status)
    VALUES (v_email, NULL, v_name, v_role, ''Invited'')
    RETURNING user_id INTO v_uid;
  v_tok := RAWTOHEX(DBMS_CRYPTO.RANDOMBYTES(32));
  INSERT INTO oc_invites (user_id, invite_token, expires_on)
    VALUES (v_uid, v_tok, SYSTIMESTAMP + INTERVAL ''7'' DAY);
  COMMIT;
  -- *** Send invite email (non-blocking) ***
  BEGIN oc_send_invite_email(v_email, v_name, v_tok); EXCEPTION WHEN OTHERS THEN NULL; END;
  HTP.P(''{"status":"invited","email":"'' || v_email
    || ''","inviteToken":"'' || v_tok
    || ''","userId":'' || v_uid || ''}'');
END;'
  );

  -- ═══════════ POST /oc/auth/set-password ═══════════
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'set-password');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'set-password', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => '
DECLARE
  v_tok    VARCHAR2(64)  := :invite_token;
  v_pw     VARCHAR2(255) := :password;
  v_uid    NUMBER; v_email VARCHAR2(255);
BEGIN
  BEGIN
    SELECT i.user_id, u.email INTO v_uid, v_email
      FROM oc_invites i JOIN oc_users u ON u.user_id = i.user_id
     WHERE i.invite_token = v_tok AND i.used = ''N'' AND i.expires_on > SYSTIMESTAMP;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    OWA_UTIL.STATUS_LINE(400,''Bad Request'');
    HTP.P(''{"error":"Invalid or expired invite token"}''); RETURN;
  END;
  IF v_pw IS NULL OR LENGTH(v_pw) < 6 THEN
    OWA_UTIL.STATUS_LINE(400,''Bad Request'');
    HTP.P(''{"error":"Password must be at least 6 characters"}''); RETURN;
  END IF;
  UPDATE oc_users SET password_hash = oc_hash_password(v_email, v_pw),
                      status = ''Active''
   WHERE user_id = v_uid;
  UPDATE oc_invites SET used = ''Y'' WHERE invite_token = v_tok;
  COMMIT;
  HTP.P(''{"status":"activated","email":"'' || v_email || ''"}'');
END;'
  );

  -- ═══════════ PUT /oc/auth/users/:user_id ═══════════
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'users/:user_id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'users/:user_id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => '
DECLARE v_id NUMBER := :user_id;
BEGIN
  UPDATE oc_users SET role = NVL(:role, role), status = NVL(:status, status),
    full_name = NVL(:full_name, full_name) WHERE user_id = v_id;
  COMMIT;
  IF SQL%ROWCOUNT = 0 THEN
    OWA_UTIL.STATUS_LINE(404,''Not Found'');
    HTP.P(''{"error":"User not found"}'');
  ELSE HTP.P(''{"status":"updated"}'');
  END IF;
END;'
  );

  -- ═══════════ POST /oc/auth/resend-invite (+ SEND EMAIL) ═══════════
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'resend-invite');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'resend-invite', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => '
DECLARE
  v_uid NUMBER := :user_id; v_tok VARCHAR2(64);
  v_email VARCHAR2(255); v_name VARCHAR2(200);
BEGIN
  SELECT email, full_name INTO v_email, v_name
    FROM oc_users WHERE user_id = v_uid AND status = ''Invited'';
  UPDATE oc_invites SET used = ''Y'' WHERE user_id = v_uid AND used = ''N'';
  v_tok := RAWTOHEX(DBMS_CRYPTO.RANDOMBYTES(32));
  INSERT INTO oc_invites (user_id, invite_token, expires_on)
    VALUES (v_uid, v_tok, SYSTIMESTAMP + INTERVAL ''7'' DAY);
  COMMIT;
  -- *** Resend invite email (non-blocking) ***
  BEGIN oc_send_invite_email(v_email, v_name, v_tok); EXCEPTION WHEN OTHERS THEN NULL; END;
  HTP.P(''{"status":"resent","inviteToken":"'' || v_tok || ''","email":"'' || v_email || ''"}'');
EXCEPTION WHEN NO_DATA_FOUND THEN
  OWA_UTIL.STATUS_LINE(400,''Bad Request'');
  HTP.P(''{"error":"User not found or not in Invited status"}'');
END;'
  );

  COMMIT;
END;
/
