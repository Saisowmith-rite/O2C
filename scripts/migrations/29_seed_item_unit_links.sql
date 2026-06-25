--==============================================================
-- migrations/29_seed_item_unit_links.sql
-- O2C Platform — Backfill unit links on the standard seeded items
--
-- The standard catalogue items were seeded before items carried a
-- unit_id, so their unit is NULL and the Rate Card "Add Line" Unit
-- (now derived from the Item) shows blank. This links each standard
-- item to its natural unit so the auto-fill works.
--
-- Idempotent: only sets unit_id where it is currently NULL, and only
-- if the target unit isn't already tagged to another item (respects
-- uk_oc_item_unit). Safe to re-run. Adjust/extend the mapping as needed.
-- Depends on: 27_item_unit_link.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT -- Link standard items -> standard units (only where item.unit_id is NULL)
UPDATE oc_catalogue_item i
   SET i.unit_id = (
        SELECT u.unit_id
          FROM oc_catalogue_unit u
         WHERE u.unit_name = CASE i.item_name
                               WHEN 'Emails'                 THEN 'Per Email'
                               WHEN 'Voice Calls'            THEN 'Per Minute'
                               WHEN 'Transactions Processed' THEN 'Per Transaction'
                               WHEN 'Invoices Processed'     THEN 'Per Invoice'
                               WHEN 'Tickets Resolved'       THEN 'Per Ticket'
                             END)
 WHERE i.unit_id IS NULL
   AND i.item_name IN ('Emails','Voice Calls','Transactions Processed','Invoices Processed','Tickets Resolved')
   AND EXISTS (SELECT 1 FROM oc_catalogue_unit u2
                WHERE u2.unit_name = CASE i.item_name
                               WHEN 'Emails'                 THEN 'Per Email'
                               WHEN 'Voice Calls'            THEN 'Per Minute'
                               WHEN 'Transactions Processed' THEN 'Per Transaction'
                               WHEN 'Invoices Processed'     THEN 'Per Invoice'
                               WHEN 'Tickets Resolved'       THEN 'Per Ticket'
                             END
                  AND u2.unit_id NOT IN (SELECT unit_id FROM oc_catalogue_item WHERE unit_id IS NOT NULL));

COMMIT;

PROMPT >> migrations/29_seed_item_unit_links.sql complete.
