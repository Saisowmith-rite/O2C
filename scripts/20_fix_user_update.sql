/*******************************************************************************
 * 20_fix_user_update.sql
 *
 * Fixes "User not found" on PUT /oc/auth/users/:user_id by:
 *   1. Using schema-qualified table names in all PL/SQL handlers
 *   2. Dropping and recreating just the users/:user_id template
 *
 * Run as the ORDS schema owner (same user who ran previous scripts).
 ******************************************************************************/

BEGIN
  -- Define template (creates if not exists, no-op if already exists)
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.auth', p_pattern => 'users/:user_id');

  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.auth',
    p_pattern      => 'users/:user_id',
    p_method       => 'PUT',
    p_source_type  => ORDS.source_type_plsql,
    p_source       => '
DECLARE
  v_id NUMBER := COALESCE(TO_NUMBER(:user_id), 0);
BEGIN
  UPDATE cleanserite.oc_users
     SET role      = NVL(:role,      role),
         status    = NVL(:status,    status),
         full_name = NVL(:full_name, full_name)
   WHERE user_id = v_id;
  COMMIT;
  IF SQL%ROWCOUNT = 0 THEN
    OWA_UTIL.STATUS_LINE(404, ''Not Found'');
    HTP.P(''{"error":"User not found"}'');
  ELSE
    HTP.P(''{"status":"updated","user_id":'' || v_id || ''}'');
  END IF;
END;'
  );

  COMMIT;
END;
/
