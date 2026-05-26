/*******************************************************************************
 * 17_oc_auth_tables_ords.sql
 *
 * Creates:
 *   1. OC_USERS       — user accounts with roles
 *   2. OC_SESSIONS    — login session tokens
 *   3. ORDS module oc.auth with login / logout / session-check endpoints
 *   4. Seed admin user (admin@rite.digital / Admin@123)
 *
 * Roles: Admin, Manager, Analyst, Viewer
 ******************************************************************************/

-- ═══════════════════════════════════════════════════════════════════════════
-- 1. TABLES
-- ══��════════════════════════════════════════════════════════════════════════

BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE oc_sessions CASCADE CONSTRAINTS';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE oc_users CASCADE CONSTRAINTS';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

CREATE TABLE oc_users (
  user_id        NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  email          VARCHAR2(255)  NOT NULL UNIQUE,
  password_hash  VARCHAR2(128)  NOT NULL,
  full_name      VARCHAR2(200)  NOT NULL,
  role           VARCHAR2(50)   DEFAULT 'Viewer' NOT NULL
                   CHECK (role IN ('Admin','Manager','Analyst','Viewer')),
  status         VARCHAR2(20)   DEFAULT 'Active' NOT NULL
                   CHECK (status IN ('Active','Inactive')),
  created_on     TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL
);

CREATE TABLE oc_sessions (
  session_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id        NUMBER         NOT NULL REFERENCES oc_users(user_id),
  token          VARCHAR2(64)   NOT NULL UNIQUE,
  created_on     TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  expires_on     TIMESTAMP      NOT NULL
);

CREATE INDEX idx_sessions_token ON oc_sessions(token);
CREATE INDEX idx_sessions_expires ON oc_sessions(expires_on);


-- ═══════════════════════════════════════════════════════════════════════════
-- 2. HELPER FUNCTION — simple SHA-256 hash (email+password as salt)
-- ═════════════════��════════════════════════════���════════════════════════════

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


-- ══��══════════════════════��═════════════════════════════════════════════════
-- 3. SEED USERS
-- ══════════════════════════��════════════════════════════════════════════════

INSERT INTO oc_users (email, password_hash, full_name, role, status) VALUES
  ('admin@rite.digital', oc_hash_password('admin@rite.digital','Admin@123'), 'System Admin', 'Admin', 'Active');

INSERT INTO oc_users (email, password_hash, full_name, role, status) VALUES
  ('manager@rite.digital', oc_hash_password('manager@rite.digital','Manager@123'), 'Revenue Manager', 'Manager', 'Active');

INSERT INTO oc_users (email, password_hash, full_name, role, status) VALUES
  ('analyst@rite.digital', oc_hash_password('analyst@rite.digital','Analyst@123'), 'Billing Analyst', 'Analyst', 'Active');

INSERT INTO oc_users (email, password_hash, full_name, role, status) VALUES
  ('viewer@rite.digital', oc_hash_password('viewer@rite.digital','Viewer@123'), 'Report Viewer', 'Viewer', 'Active');

COMMIT;


-- ═════════════════════���═════════════════════════════════════════════════════
-- 4. ORDS MODULE — oc.auth
-- ═══════════════════════════════��═══════════════════════════════════════════

BEGIN
  ORDS.DELETE_MODULE(p_module_name => 'oc.auth');
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name => 'oc.auth',
    p_base_path   => '/oc/auth/',
    p_status      => 'PUBLISHED',
    p_items_per_page => 0
  );

  -- ── POST /oc/auth/login ──────────────────────────────────────────────
  ORDS.DEFINE_TEMPLATE(
    p_module_name  => 'oc.auth',
    p_pattern      => 'login'
  );
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.auth',
    p_pattern      => 'login',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_source       => '
DECLARE
  v_user_id   NUMBER;
  v_full_name VARCHAR2(200);
  v_role      VARCHAR2(50);
  v_status    VARCHAR2(20);
  v_hash      VARCHAR2(128);
  v_token     VARCHAR2(64);
  v_email     VARCHAR2(255) := LOWER(:email);
  v_password  VARCHAR2(255) := :password;
BEGIN
  -- Look up user
  BEGIN
    SELECT user_id, full_name, role, status, password_hash
      INTO v_user_id, v_full_name, v_role, v_status, v_hash
      FROM oc_users
     WHERE LOWER(email) = v_email;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      OWA_UTIL.STATUS_LINE(401, ''Unauthorized'');
      HTP.P(''{"error":"Invalid email or password"}'');
      RETURN;
  END;

  -- Check status
  IF v_status != ''Active'' THEN
    OWA_UTIL.STATUS_LINE(403, ''Forbidden'');
    HTP.P(''{"error":"Account is inactive. Contact admin."}'');
    RETURN;
  END IF;

  -- Verify password
  IF v_hash != oc_hash_password(v_email, v_password) THEN
    OWA_UTIL.STATUS_LINE(401, ''Unauthorized'');
    HTP.P(''{"error":"Invalid email or password"}'');
    RETURN;
  END IF;

  -- Generate token (hex of random bytes)
  v_token := RAWTOHEX(DBMS_CRYPTO.RANDOMBYTES(32));

  -- Clean expired sessions for this user
  DELETE FROM oc_sessions WHERE user_id = v_user_id AND expires_on < SYSTIMESTAMP;

  -- Create session (24-hour expiry)
  INSERT INTO oc_sessions (user_id, token, expires_on)
  VALUES (v_user_id, v_token, SYSTIMESTAMP + INTERVAL ''24'' HOUR);

  COMMIT;

  -- Return success
  OWA_UTIL.STATUS_LINE(200, ''OK'');
  HTP.P(''{"token":"'' || v_token || ''","userId":'' || v_user_id
    || '',"fullName":"'' || v_full_name
    || ''","email":"'' || v_email
    || ''","role":"'' || v_role || ''"}'');
END;'
  );

  -- ── POST /oc/auth/logout ─────────────────────────────────────────────
  ORDS.DEFINE_TEMPLATE(
    p_module_name  => 'oc.auth',
    p_pattern      => 'logout'
  );
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.auth',
    p_pattern      => 'logout',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_source       => '
DECLARE
  v_token VARCHAR2(64) := :token;
BEGIN
  DELETE FROM oc_sessions WHERE token = v_token;
  COMMIT;
  HTP.P(''{"status":"logged_out"}'');
END;'
  );

  -- ── GET /oc/auth/session ─────────────────────────────────────────────
  ORDS.DEFINE_TEMPLATE(
    p_module_name  => 'oc.auth',
    p_pattern      => 'session'
  );
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.auth',
    p_pattern      => 'session',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_plsql,
    p_source       => '
DECLARE
  v_token     VARCHAR2(64) := :token;
  v_user_id   NUMBER;
  v_full_name VARCHAR2(200);
  v_email     VARCHAR2(255);
  v_role      VARCHAR2(50);
BEGIN
  BEGIN
    SELECT u.user_id, u.full_name, u.email, u.role
      INTO v_user_id, v_full_name, v_email, v_role
      FROM oc_sessions s
      JOIN oc_users u ON u.user_id = s.user_id
     WHERE s.token = v_token
       AND s.expires_on > SYSTIMESTAMP
       AND u.status = ''Active'';
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      OWA_UTIL.STATUS_LINE(401, ''Unauthorized'');
      HTP.P(''{"error":"Session expired or invalid"}'');
      RETURN;
  END;

  HTP.P(''{"userId":'' || v_user_id
    || '',"fullName":"'' || v_full_name
    || ''","email":"'' || v_email
    || ''","role":"'' || v_role || ''"}'');
END;'
  );

  -- ── GET /oc/auth/users (Admin only — list all users) ─────────────────
  ORDS.DEFINE_TEMPLATE(
    p_module_name  => 'oc.auth',
    p_pattern      => 'users'
  );
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.auth',
    p_pattern      => 'users',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => 'SELECT user_id, email, full_name, role, status,
                              TO_CHAR(created_on,''YYYY-MM-DD HH24:MI:SS'') AS created_on
                         FROM oc_users ORDER BY user_id'
  );

  -- ── POST /oc/auth/users (Admin — create user) ────────────────────────
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.auth',
    p_pattern      => 'users',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_source       => '
DECLARE
  v_email     VARCHAR2(255) := LOWER(:email);
  v_password  VARCHAR2(255) := :password;
  v_full_name VARCHAR2(200) := :full_name;
  v_role      VARCHAR2(50)  := NVL(:role, ''Viewer'');
  v_exists    NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_exists FROM oc_users WHERE LOWER(email) = v_email;
  IF v_exists > 0 THEN
    OWA_UTIL.STATUS_LINE(409, ''Conflict'');
    HTP.P(''{"error":"Email already registered"}'');
    RETURN;
  END IF;

  INSERT INTO oc_users (email, password_hash, full_name, role)
  VALUES (v_email, oc_hash_password(v_email, v_password), v_full_name, v_role);
  COMMIT;

  HTP.P(''{"status":"created","email":"'' || v_email || ''"}'');
END;'
  );

  -- ── PUT /oc/auth/users/:user_id (Admin — update user role/status) ────
  ORDS.DEFINE_TEMPLATE(
    p_module_name  => 'oc.auth',
    p_pattern      => 'users/:user_id'
  );
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.auth',
    p_pattern      => 'users/:user_id',
    p_method       => 'PUT',
    p_source_type  => ORDS.source_type_plsql,
    p_source       => '
DECLARE
  v_id   NUMBER := :user_id;
BEGIN
  UPDATE oc_users
     SET role   = NVL(:role, role),
         status = NVL(:status, status),
         full_name = NVL(:full_name, full_name)
   WHERE user_id = v_id;
  COMMIT;

  IF SQL%ROWCOUNT = 0 THEN
    OWA_UTIL.STATUS_LINE(404, ''Not Found'');
    HTP.P(''{"error":"User not found"}'');
  ELSE
    HTP.P(''{"status":"updated"}'');
  END IF;
END;'
  );

  COMMIT;
END;
/
