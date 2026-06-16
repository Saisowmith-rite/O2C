--==============================================================
-- core/ords/06_ords_date_format.sql
-- O2C Platform — Date Format ORDS Module (oc.date-format)
--
-- Base path: /oc/date-format/
-- Endpoints:
--   GET  list                   → all date formats
--   GET  active                 → currently active format
--   PUT  :format_id/activate    → set active (deactivates others)
--
-- Depends on: core/08_date_format.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.date-format'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.date-format',
    p_base_path      => '/oc/date-format/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Date Format configuration.'
  );
  COMMIT;
END;
/


-- ── GET /oc/date-format/list ─────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.date-format', p_pattern => 'list');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.date-format', p_pattern => 'list', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT format_id, format_key, format_label, format_display, is_active
        FROM oc_date_format
       ORDER BY format_id
    ]');
  COMMIT;
END;
/


-- ── GET /oc/date-format/active ───────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.date-format', p_pattern => 'active');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.date-format', p_pattern => 'active', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT format_id, format_key, format_label, format_display, is_active
        FROM oc_date_format
       WHERE is_active = 'Y'
    ]');
  COMMIT;
END;
/


-- ── PUT /oc/date-format/:format_id/activate ──────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.date-format', p_pattern => ':format_id/activate');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.date-format',
    p_pattern       => ':format_id/activate',
    p_method        => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body       CLOB   := :body_text;
  l_updated_by VARCHAR2(100);
  l_cnt        NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_cnt FROM oc_date_format WHERE format_id = :format_id;
  IF l_cnt = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Date format not found"}');
    RETURN;
  END IF;

  l_updated_by := NVL(JSON_VALUE(l_body, '$.updated_by'), 'VBCS_USER');

  UPDATE oc_date_format SET is_active = 'N' WHERE is_active = 'Y';
  UPDATE oc_date_format SET is_active = 'Y' WHERE format_id = :format_id;
  COMMIT;

  HTP.P('{"formatId":' || :format_id || ',"status":"activated"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


PROMPT >> core/ords/06_ords_date_format.sql complete.
PROMPT >> Module: oc.date-format  Base path: /oc/date-format/
PROMPT >> Endpoints: GET list, GET active, PUT :format_id/activate
