--==============================================================
-- migrations/28_active_items_unit_lov.sql
-- O2C Platform — active-items LOV returns the item's tagged unit
--
-- Redefines oc.lov active-items to also return unit_id + unit_name
-- (the item's tagged unit), so the Rate Card "Add Line" dialog can
-- auto-fill the Unit when an Item is selected.
--
-- Also (re)defines oc.lov 'opportunities' (template + handler). The
-- 'opportunities' LOV handler lives only in migrations, not in
-- core/ords/02_ords_lov.sql; if that core script was re-run it would
-- have dropped 'opportunities' (→ 404). This restores it idempotently
-- alongside the active-items change so a single run leaves oc.lov whole.
--
-- Idempotent: redefining a template/handler replaces it. Safe to re-run.
-- Depends on: 27_item_unit_link.sql (oc_catalogue_item.unit_id)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT -- redefine oc.lov active-items (with unit)
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-items',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT i.item_id, i.item_name, i.description,
             i.unit_id, u.unit_name
        FROM oc_catalogue_item i
        LEFT JOIN oc_catalogue_unit u ON u.unit_id = i.unit_id
       WHERE i.status = 'Active'
       ORDER BY UPPER(i.item_name)
    ]');
  COMMIT;
END;
/

PROMPT -- restore oc.lov opportunities (template + handler; JOIN customer for client_name)
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'opportunities');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'opportunities',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT o.opportunity_id,
             o.opportunity_name,
             o.client_id,
             c.customer_name AS client_name,
             o.status
        FROM oc_opportunities_master o
        JOIN oc_customer c ON c.customer_id = o.client_id
       WHERE o.status NOT IN ('Cancelled', 'Lost')
       ORDER BY UPPER(o.opportunity_name)
    ]');
  COMMIT;
END;
/

PROMPT >> migrations/28_active_items_unit_lov.sql complete.
