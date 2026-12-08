-- Add Odoo stock count snapshots. Caller rolls back on any error.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v6_precondition (version INTEGER NOT NULL CHECK (version = 5));
INSERT OR ROLLBACK INTO matjari_v6_precondition SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v6_precondition;

-- Odoo False maps to NULL. A fresh read is needed for pre-v6 records.
ALTER TABLE product_template ADD COLUMN tracking TEXT CHECK (tracking IN ('lot', 'serial'));
ALTER TABLE stock_quant ADD COLUMN inventory_quantity TEXT;
ALTER TABLE stock_quant ADD COLUMN inventory_quantity_set INTEGER CHECK (inventory_quantity_set IN (0, 1));
ALTER TABLE stock_quant ADD COLUMN inventory_diff_quantity TEXT;
ALTER TABLE stock_quant ADD COLUMN inventory_date TEXT;
ALTER TABLE stock_quant ADD COLUMN last_count_date TEXT;
ALTER TABLE stock_quant ADD COLUMN is_outdated INTEGER CHECK (is_outdated IN (0, 1));
-- Remote res.users identifier, scoped to the current Odoo database.
ALTER TABLE stock_quant ADD COLUMN user_id INTEGER;
CREATE INDEX stock_quant_inventory_schedule_idx ON stock_quant(user_id, inventory_date);

DELETE FROM sync_cursor WHERE model IN ('product.template', 'stock.quant');
PRAGMA user_version = 6;
COMMIT;
