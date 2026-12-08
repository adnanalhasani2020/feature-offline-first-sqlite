-- V20: removal strategies and storage capacity.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v20_guard (previous_version INTEGER CHECK(previous_version=19));
INSERT OR ROLLBACK INTO matjari_v20_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v20_guard;
CREATE TABLE product_removal (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, method TEXT NOT NULL, write_date TEXT
);
CREATE TABLE stock_storage_category (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, max_weight TEXT, allow_new_product TEXT,
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, weight_uom_name TEXT, write_date TEXT
);
CREATE TABLE stock_storage_category_capacity (
 id INTEGER PRIMARY KEY, storage_category_id INTEGER NOT NULL REFERENCES stock_storage_category(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 product_id INTEGER REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, package_type_id INTEGER REFERENCES stock_package_type(id) DEFERRABLE INITIALLY DEFERRED,
 quantity TEXT NOT NULL, uom_id INTEGER REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED, company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT
);
CREATE TABLE stock_putaway_rule (
 id INTEGER PRIMARY KEY, product_id INTEGER REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, category_id INTEGER REFERENCES product_category(id) DEFERRABLE INITIALLY DEFERRED,
 location_in_id INTEGER REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED, location_out_id INTEGER REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED,
 sequence INTEGER, company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 storage_category_id INTEGER REFERENCES stock_storage_category(id) DEFERRABLE INITIALLY DEFERRED, active INTEGER CHECK(active IN(0,1)),
 sublocation TEXT, write_date TEXT
);
CREATE TABLE stock_putaway_rule_package_type_rel (
 rule_id INTEGER NOT NULL REFERENCES stock_putaway_rule(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 package_type_id INTEGER NOT NULL REFERENCES stock_package_type(id) DEFERRABLE INITIALLY DEFERRED,
 PRIMARY KEY(rule_id,package_type_id)
);
ALTER TABLE product_category ADD COLUMN removal_strategy_id INTEGER REFERENCES product_removal(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE product_category ADD COLUMN packaging_reserve_method TEXT;
ALTER TABLE stock_location ADD COLUMN parent_path TEXT;
ALTER TABLE stock_location ADD COLUMN replenish_location INTEGER CHECK(replenish_location IN(0,1));
ALTER TABLE stock_location ADD COLUMN removal_strategy_id INTEGER REFERENCES product_removal(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_location ADD COLUMN cyclic_inventory_frequency INTEGER;
ALTER TABLE stock_location ADD COLUMN last_inventory_date TEXT;
ALTER TABLE stock_location ADD COLUMN next_inventory_date TEXT;
ALTER TABLE stock_location ADD COLUMN storage_category_id INTEGER REFERENCES stock_storage_category(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_location ADD COLUMN net_weight TEXT;
ALTER TABLE stock_location ADD COLUMN forecast_weight TEXT;
ALTER TABLE stock_location ADD COLUMN is_empty INTEGER CHECK(is_empty IN(0,1));
ALTER TABLE stock_location ADD COLUMN storage_fetched_at TEXT;
ALTER TABLE stock_route ADD COLUMN supplier_wh_id INTEGER REFERENCES stock_warehouse(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE uom_uom ADD COLUMN package_type_id INTEGER REFERENCES stock_package_type(id) DEFERRABLE INITIALLY DEFERRED;
CREATE INDEX putaway_location_sequence_idx ON stock_putaway_rule(location_in_id,sequence);
CREATE INDEX storage_capacity_category_idx ON stock_storage_category_capacity(storage_category_id);
DELETE FROM sync_cursor WHERE model IN ('product.removal','stock.storage.category','stock.storage.category.capacity','stock.putaway.rule','product.category','stock.location','stock.route','uom.uom');
PRAGMA user_version = 20;
COMMIT;
