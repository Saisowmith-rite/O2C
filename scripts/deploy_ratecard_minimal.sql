-- Minimal test: create JUST the oc.ratecard ORDS module
-- Run this in SQL Developer Web worksheet
-- Step 1: paste and run this block

BEGIN
  -- Remove old module if exists
  BEGIN
    ORDS.DELETE_MODULE(p_module_name => 'oc.ratecard');
    COMMIT;
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  -- Create module
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.ratecard',
    p_base_path      => '/oc/ratecards/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Rate Card module');

  -- List endpoint
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.ratecard',
    p_pattern     => 'list');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => 'list',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT rate_card_id, rate_card_number, client_name,
             opportunity_name, currency_code, contract_number,
             status, created_by, created_on, line_count
        FROM v_oc_rate_card_summary
       WHERE (:status IS NULL OR status = :status)
         AND (:client_name IS NULL OR UPPER(client_name) LIKE '%' || UPPER(:client_name) || '%')
       ORDER BY created_on DESC
    ]');

  COMMIT;
END;
/

-- Verify
SELECT name, uri_prefix, status FROM user_ords_modules WHERE name = 'oc.ratecard';
