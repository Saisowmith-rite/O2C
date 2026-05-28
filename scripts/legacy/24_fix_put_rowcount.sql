/*******************************************************************************
 * 24_fix_put_rowcount.sql
 *
 * Fixes the false "Update failed" 500 error on PUT /oc/auth/users/:user_id.
 *
 * Root cause: Workspace Manager (workspace: LIVE) rewrites UPDATE internally
 * as row-version operations. SQL%ROWCOUNT after an UPDATE on a WM-versioned
 * table returns 0 even when the row was successfully committed — confirmed by
 * the GET /users response showing the new full_name after the "failed" PUT.
 *
 * Fix: remove the SQL%ROWCOUNT check. Row existence is already validated by
 * the SELECT...INTO above, so returning success after COMMIT is correct.
 *
 * Run as CLEANSERITE.
 ******************************************************************************/

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.auth',
    p_pattern      => 'users/:user_id',
    p_method       => 'PUT',
    p_source_type  => ORDS.source_type_plsql,
    p_source       => '
DECLARE
  v_id     NUMBER;
  v_role   VARCHAR2(50);
  v_status VARCHAR2(20);
  v_name   VARCHAR2(200);
BEGIN
  BEGIN
    v_id := TO_NUMBER(:user_id);
  EXCEPTION WHEN OTHERS THEN
    OWA_UTIL.STATUS_LINE(400, ''Bad Request'');
    HTP.P(''{"error":"Invalid user_id"}'');
    RETURN;
  END;

  -- Validate row exists and read current values
  BEGIN
    SELECT role, status, full_name
      INTO v_role, v_status, v_name
      FROM oc_users WHERE user_id = v_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    OWA_UTIL.STATUS_LINE(404, ''Not Found'');
    HTP.P(''{"error":"User not found"}'');
    RETURN;
  END;

  -- Apply incoming values (only if provided)
  IF :full_name IS NOT NULL THEN v_name   := :full_name; END IF;
  IF :role      IS NOT NULL THEN v_role   := :role;      END IF;
  IF :status    IS NOT NULL THEN v_status := :status;    END IF;

  -- Ensure LIVE WM workspace (guards against connection pool workspace drift)
  BEGIN DBMS_WM.GotoWorkspace(''LIVE''); EXCEPTION WHEN OTHERS THEN NULL; END;

  -- UPDATE using only PL/SQL variables in SET (avoids WM NVL-column rewrite issue)
  UPDATE oc_users
     SET role      = v_role,
         status    = v_status,
         full_name = v_name
   WHERE user_id   = v_id;
  COMMIT;

  -- SQL%ROWCOUNT is unreliable on WM-versioned tables — do NOT check it.
  -- Row existence was already validated by SELECT above; COMMIT persists the change.
  HTP.P(''{"status":"updated","user_id":'' || v_id || ''}'');
END;'
  );
  COMMIT;
END;
/
