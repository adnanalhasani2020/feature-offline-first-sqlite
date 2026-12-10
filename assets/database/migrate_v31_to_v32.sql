-- V32: grocery expiry, stock batch and package traceability (Odoo 20).
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v32_guard(previous_version INTEGER CHECK(previous_version=31));
INSERT OR ROLLBACK INTO matjari_v32_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v32_guard;
CREATE TABLE stock_picking_batch (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, description TEXT,
 user_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED,
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 state TEXT, priority TEXT, picking_type_id INTEGER REFERENCES stock_picking_type(id) DEFERRABLE INITIALLY DEFERRED,
 warehouse_id INTEGER REFERENCES stock_warehouse(id) DEFERRABLE INITIALLY DEFERRED,
 picking_type_code TEXT, scheduled_date TEXT, is_wave INTEGER CHECK(is_wave IN(0,1)),
 estimated_shipping_weight TEXT, estimated_shipping_volume TEXT, properties TEXT, write_date TEXT
);
CREATE TABLE stock_package_history (
 id INTEGER PRIMARY KEY, company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 location_id INTEGER REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED,
 location_dest_id INTEGER REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED,
 package_id INTEGER NOT NULL REFERENCES stock_package(id) DEFERRABLE INITIALLY DEFERRED,
 package_name TEXT NOT NULL, package_type_id INTEGER REFERENCES stock_package_type(id) DEFERRABLE INITIALLY DEFERRED,
 parent_orig_id INTEGER REFERENCES stock_package(id) DEFERRABLE INITIALLY DEFERRED, parent_orig_name TEXT,
 parent_dest_id INTEGER REFERENCES stock_package(id) DEFERRABLE INITIALLY DEFERRED, parent_dest_name TEXT,
 outermost_dest_id INTEGER REFERENCES stock_package(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT
);
-- Local projection of stock.package.history.picking_ids; not a claim about Odoo's physical relation name.
CREATE TABLE stock_package_history_picking_rel (
 history_id INTEGER NOT NULL REFERENCES stock_package_history(id) DEFERRABLE INITIALLY DEFERRED,
 picking_id INTEGER NOT NULL REFERENCES stock_picking(id) DEFERRABLE INITIALLY DEFERRED,
 PRIMARY KEY(history_id,picking_id)
);
-- Local projection of stock.lot.partner_ids.
CREATE TABLE stock_lot_partner_rel (
 lot_id INTEGER NOT NULL REFERENCES stock_lot(id) DEFERRABLE INITIALLY DEFERRED,
 partner_id INTEGER NOT NULL REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
 PRIMARY KEY(lot_id,partner_id)
);
ALTER TABLE product_template ADD COLUMN use_expiration_date INTEGER CHECK(use_expiration_date IN(0,1));
ALTER TABLE product_template ADD COLUMN expiration_time INTEGER;
ALTER TABLE product_template ADD COLUMN use_time INTEGER;
ALTER TABLE product_template ADD COLUMN removal_time INTEGER;
ALTER TABLE product_template ADD COLUMN alert_time INTEGER;
ALTER TABLE stock_lot ADD COLUMN use_expiration_date INTEGER CHECK(use_expiration_date IN(0,1));
ALTER TABLE stock_lot ADD COLUMN expiration_date TEXT;
ALTER TABLE stock_lot ADD COLUMN use_date TEXT;
ALTER TABLE stock_lot ADD COLUMN removal_date TEXT;
ALTER TABLE stock_lot ADD COLUMN alert_date TEXT;
ALTER TABLE stock_lot ADD COLUMN product_expiry_alert INTEGER CHECK(product_expiry_alert IN(0,1));
ALTER TABLE stock_lot ADD COLUMN product_expiry_reminded INTEGER CHECK(product_expiry_reminded IN(0,1));
ALTER TABLE stock_lot ADD COLUMN product_qty TEXT;
ALTER TABLE stock_lot ADD COLUMN lot_properties TEXT;
ALTER TABLE stock_move_line ADD COLUMN expiration_date TEXT;
ALTER TABLE stock_move_line ADD COLUMN removal_date TEXT;
ALTER TABLE stock_move_line ADD COLUMN is_expired INTEGER CHECK(is_expired IN(0,1));
ALTER TABLE stock_move_line ADD COLUMN use_expiration_date INTEGER CHECK(use_expiration_date IN(0,1));
ALTER TABLE stock_move_line ADD COLUMN package_history_id INTEGER REFERENCES stock_package_history(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_move_line ADD COLUMN batch_id INTEGER REFERENCES stock_picking_batch(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_quant ADD COLUMN expiration_date TEXT;
ALTER TABLE stock_quant ADD COLUMN removal_date TEXT;
ALTER TABLE stock_quant ADD COLUMN use_expiration_date INTEGER CHECK(use_expiration_date IN(0,1));
ALTER TABLE stock_quant ADD COLUMN uom_id INTEGER REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_quant ADD COLUMN storage_category_id INTEGER REFERENCES stock_storage_category(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_quant ADD COLUMN cyclic_inventory_frequency INTEGER;
ALTER TABLE stock_picking ADD COLUMN batch_id INTEGER REFERENCES stock_picking_batch(id) DEFERRABLE INITIALLY DEFERRED;
CREATE INDEX stock_lot_expiry_idx ON stock_lot(company_id,expiration_date);
CREATE INDEX stock_quant_removal_idx ON stock_quant(product_id,location_id,removal_date);
CREATE INDEX stock_picking_batch_idx ON stock_picking(batch_id);
CREATE INDEX stock_package_history_package_idx ON stock_package_history(package_id);
CREATE INDEX stock_move_line_package_history_idx ON stock_move_line(package_history_id);
DELETE FROM sync_cursor WHERE model IN ('product.template','product.product','stock.lot','stock.quant','stock.move.line','stock.picking','stock.picking.batch','stock.package.history');
PRAGMA user_version = 32;
COMMIT;
