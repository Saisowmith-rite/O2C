--==============================================================
-- core/06_auth.sql
-- O2C Platform — Authentication Tables, Hash Function, Seed Admin
--
-- Creates: OC_USERS, OC_SESSIONS, OC_INVITES
-- Creates: oc_hash_password function
-- Seeds:   admin@rite.digital / Admin@123
--
-- ORDS module oc.auth is in core/ords/04_ords_auth.sql
--
-- Idempotent: DROP + CREATE pattern (safe for fresh install).
-- Depends on: nothing (standalone)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] Auth Tables: OC_USERS, OC_SESSIONS, OC_INVITES
PROMPT ============================================================

BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_invites  CASCADE CONSTRAINTS'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_sessions CASCADE CONSTRAINTS'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE oc_users    CASCADE CONSTRAINTS'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE TABLE oc_users (
  USER_ID        NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  EMAIL          VARCHAR2(255)  NOT NULL,
  PASSWORD_HASH  VARCHAR2(128),
  FULL_NAME      VARCHAR2(200)  NOT NULL,
  ROLE           VARCHAR2(50)   DEFAULT 'PM' NOT NULL,
  STATUS         VARCHAR2(20)   DEFAULT 'Invited' NOT NULL,
  CREATED_ON     TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT uk_oc_users_email UNIQUE (email),
  CONSTRAINT chk_oc_users_role   CHECK (role IN ('Admin','PM','PMO','Rate Card Approver','Finance')),
  CONSTRAINT chk_oc_users_status CHECK (status IN ('Active','Inactive','Invited'))
);

CREATE TABLE oc_sessions (
  SESSION_ID  NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  USER_ID     NUMBER         NOT NULL,
  TOKEN       VARCHAR2(64)   NOT NULL,
  CREATED_ON  TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  EXPIRES_ON  TIMESTAMP      NOT NULL,
  CONSTRAINT uk_oc_sessions_token UNIQUE (token),
  CONSTRAINT fk_oc_sessions_user  FOREIGN KEY (user_id) REFERENCES oc_users(user_id)
);

CREATE TABLE oc_invites (
  INVITE_ID     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  USER_ID       NUMBER         NOT NULL,
  INVITE_TOKEN  VARCHAR2(64)   NOT NULL,
  CREATED_ON    TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  EXPIRES_ON    TIMESTAMP      NOT NULL,
  USED          CHAR(1)        DEFAULT 'N',
  CONSTRAINT uk_oc_invites_token UNIQUE (invite_token),
  CONSTRAINT fk_oc_invites_user  FOREIGN KEY (user_id) REFERENCES oc_users(user_id),
  CONSTRAINT chk_oc_invites_used CHECK (used IN ('Y','N'))
);

-- token columns already indexed by their UNIQUE constraints above


PROMPT ============================================================
PROMPT [2/3] Hash Function
PROMPT ============================================================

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


PROMPT ============================================================
PROMPT [3/3] Seed Admin User  (admin@rite.digital / Admin@123)
PROMPT ============================================================

INSERT INTO oc_users (email, password_hash, full_name, role, status)
  VALUES (
    'admin@rite.digital',
    oc_hash_password('admin@rite.digital', 'Admin@123'),
    'System Admin',
    'Admin',
    'Active'
  );

COMMIT;
BEGIN DBMS_OUTPUT.PUT_LINE('Admin user seeded: admin@rite.digital'); END;
/

PROMPT >> core/06_auth.sql complete.
PROMPT >> ORDS module: run core/ords/04_ords_auth.sql
