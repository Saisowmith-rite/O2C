/*******************************************************************************
 * 18_oc_auth_v2_roles_invite.sql
 *
 * Upgrades auth system:
 *   1. New roles:  Admin, PM, PMO, Rate Card Approver, Finance
 *   2. Invite flow: Admin invites user → user sets own password
 *   3. OC_INVITES table with invite tokens
 *   4. Updated ORDS module oc.auth with invite + set-password endpoints
 *
 * Rate Card Approval Flow:
 *   Creator (PM/PMO)  →  Submit  →  PendingL1
 *   Rate Card Approver →  Approve L1  →  PendingL2
 *   Finance            →  Approve L2  →  Approved
 *   Any approver       →  Reject  →  Rejected
 *
 * SOD Rules:
 *   - L1 approver cannot be the submitter
 *   - L2 approver cannot be the L1 approver
 ******************************************************************************/

-- ═══════════════════════════════════════════════════════════════════════════
-- 1. DROP & RECREATE TABLES
-- ═══════════════════════════════════════════════════════════════════════════

BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_invites CASCADE CONSTRAINTS'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_sessions CASCADE CONSTRAINTS'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_users CASCADE CONSTRAINTS'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE TABLE oc_users (
  user_id        NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  email          VARCHAR2(255)  NOT NULL UNIQUE,
  password_hash  VARCHAR2(128),          -- NULL when invited but not yet activated
  full_name      VARCHAR2(200)  NOT NULL,
  role           VARCHAR2(50)   DEFAULT 'PM' NOT NULL
                   CHECK (role IN ('Admin','PM','PMO','Rate Card Approver','Finance')),
  status         VARCHAR2(20)   DEFAULT 'Invited' NOT NULL
                   CHECK (status IN ('Active','Inactive','Invited')),
  created_on     TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL
);

CREATE TABLE oc_sessions (
  session_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id        NUMBER         NOT NULL REFERENCES oc_users(user_id),
  token          VARCHAR2(64)   NOT NULL UNIQUE,
  created_on     TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  expires_on     TIMESTAMP      NOT NULL
);

CREATE TABLE oc_invites (
  invite_id      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id        NUMBER         NOT NULL REFERENCES oc_users(user_id),
  invite_token   VARCHAR2(64)   NOT NULL UNIQUE,
  created_on     TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  expires_on     TIMESTAMP      NOT NULL,
  used           CHAR(1)        DEFAULT 'N' CHECK (used IN ('Y','N'))
);

CREATE INDEX idx_sessions_token  ON oc_sessions(token);
CREATE INDEX idx_invites_token   ON oc_invites(invite_token);


-- ═══════════════════════════════════════════════════════════════════════════
-- 2. HASH FUNCTION (unchanged)
-- ═══════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION oc_hash_password(
  p_email    VARCHAR2,
  p_password VARCHAR2
) RETURN VARCHAR2
IS
  v_raw RAW(2000);
BEGIN
  v_raw := DBMS_CRYPTO.HASH(
    UTL_RAW.CAST_TO_RAW(LOWER(p_email) || ':' || p_password),
    DBMS_CRYPTO.HASH_SH256
  );
  RETURN RAWTOHEX(v_raw);
END;
/


-- ═══════════════════════════════════════════════════════════════════════════
-- 3. SEED ADMIN USER (only admin gets a pre-set password)
-- ═══════════════════════════════════════════════════════════════════════════

INSERT INTO oc_users (email, password_hash, full_name, role, status) VALUES
  ('admin@rite.digital', oc_hash_password('admin@rite.digital','Admin@123'),
   'System Admin', 'Admin', 'Active');

COMMIT;


-- ═══════════════════════════════════════════════════════════════════════════
-- 4. ORDS MODULE — oc.auth  (full rebuild)
-- ═══════════════════════════════════════════════════════════════════════════

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.auth'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name  => 'oc.auth',
    p_base_path    => '/oc/auth/',
    p_status       => 'PUBLISHED',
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

  -- ═══════════ POST /oc/auth/invite  (Admin invites a user) ═══════════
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
  HTP.P(''{"status":"invited","email":"'' || v_email
    || ''","inviteToken":"'' || v_tok
    || ''","userId":'' || v_uid || ''}'');
END;'
  );

  -- ═══════════ POST /oc/auth/set-password  (Invited user activates) ═══════════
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

  -- ═══════════ PUT /oc/auth/users/:user_id  (Admin updates role/status) ═══════════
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

  -- ═══════════ POST /oc/auth/resend-invite ═══════════
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'resend-invite');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.auth', p_pattern => 'resend-invite', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => '
DECLARE
  v_uid NUMBER := :user_id; v_tok VARCHAR2(64); v_email VARCHAR2(255);
BEGIN
  SELECT email INTO v_email FROM oc_users WHERE user_id = v_uid AND status = ''Invited'';
  UPDATE oc_invites SET used = ''Y'' WHERE user_id = v_uid AND used = ''N'';
  v_tok := RAWTOHEX(DBMS_CRYPTO.RANDOMBYTES(32));
  INSERT INTO oc_invites (user_id, invite_token, expires_on)
    VALUES (v_uid, v_tok, SYSTIMESTAMP + INTERVAL ''7'' DAY);
  COMMIT;
  HTP.P(''{"status":"resent","inviteToken":"'' || v_tok || ''","email":"'' || v_email || ''"}'');
EXCEPTION WHEN NO_DATA_FOUND THEN
  OWA_UTIL.STATUS_LINE(400,''Bad Request'');
  HTP.P(''{"error":"User not found or not in Invited status"}'');
END;'
  );

  COMMIT;
END;
/
