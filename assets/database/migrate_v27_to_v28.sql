-- V28: grocery and retail catalog, barcode and inventory coverage.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v28_guard (previous_version INTEGER CHECK(previous_version=27));
INSERT OR ROLLBACK INTO matjari_v28_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v28_guard;
CREATE TABLE barcode_nomenclature (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, upc_ean_conv TEXT,
 is_gs1_nomenclature INTEGER CHECK(is_gs1_nomenclature IN(0,1)), gs1_separator_fnc1 TEXT, write_date TEXT
);
CREATE TABLE barcode_rule (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, barcode_nomenclature_id INTEGER REFERENCES barcode_nomenclature(id) DEFERRABLE INITIALLY DEFERRED,
 sequence INTEGER, encoding TEXT, type TEXT, pattern TEXT NOT NULL, alias TEXT,
 gs1_content_type TEXT, gs1_decimal_usage INTEGER CHECK(gs1_decimal_usage IN(0,1)), associated_uom_id INTEGER REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT
);
CREATE TABLE product_base_unit (id INTEGER PRIMARY KEY, name TEXT NOT NULL, write_date TEXT);
-- Local projection of Odoo computed product quantities in explicit company/warehouse context.
CREATE TABLE product_warehouse_quantity_snapshot (
 product_id INTEGER NOT NULL REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, warehouse_id INTEGER NOT NULL REFERENCES stock_warehouse(id) DEFERRABLE INITIALLY DEFERRED,
 uom_id INTEGER REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED, qty_available TEXT, free_qty TEXT, incoming_qty TEXT, outgoing_qty TEXT,
 virtual_available TEXT, fetched_at TEXT NOT NULL, PRIMARY KEY(product_id,company_id,warehouse_id)
);
ALTER TABLE res_company ADD COLUMN nomenclature_id INTEGER REFERENCES barcode_nomenclature(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE res_company ADD COLUMN default_stock_location_id INTEGER REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE res_company ADD COLUMN scrap_location_id INTEGER REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE res_company ADD COLUMN internal_transit_location_id INTEGER REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE res_company ADD COLUMN annual_inventory_month TEXT;
ALTER TABLE res_company ADD COLUMN annual_inventory_day INTEGER;
ALTER TABLE res_company ADD COLUMN horizon_days INTEGER;
ALTER TABLE pos_config ADD COLUMN fallback_nomenclature_id INTEGER REFERENCES barcode_nomenclature(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE uom_uom ADD COLUMN sequence INTEGER;
ALTER TABLE uom_uom ADD COLUMN parent_path TEXT;
ALTER TABLE product_template ADD COLUMN invoice_policy TEXT;
ALTER TABLE product_template ADD COLUMN purchase_method TEXT;
ALTER TABLE product_template ADD COLUMN sale_line_warn_msg TEXT;
ALTER TABLE product_template ADD COLUMN purchase_line_warn_msg TEXT;
ALTER TABLE product_template ADD COLUMN base_unit_id INTEGER REFERENCES product_base_unit(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE product_template ADD COLUMN base_unit_count TEXT;
ALTER TABLE product_template ADD COLUMN base_unit_name TEXT;
ALTER TABLE product_template ADD COLUMN base_unit_price TEXT;
ALTER TABLE product_product ADD COLUMN price_extra TEXT;
ALTER TABLE product_product ADD COLUMN lst_price TEXT;
ALTER TABLE product_product ADD COLUMN base_unit_id INTEGER REFERENCES product_base_unit(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE product_product ADD COLUMN base_unit_count TEXT;
ALTER TABLE product_product ADD COLUMN base_unit_name TEXT;
ALTER TABLE product_product ADD COLUMN base_unit_price TEXT;
ALTER TABLE product_template_company_settings ADD COLUMN responsible_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE product_template_company_settings ADD COLUMN property_stock_inventory INTEGER REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_quant ADD COLUMN available_quantity TEXT;
ALTER TABLE stock_quant ADD COLUMN warehouse_id INTEGER REFERENCES stock_warehouse(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_quant ADD COLUMN sn_duplicated INTEGER CHECK(sn_duplicated IN(0,1));
ALTER TABLE stock_quant ADD COLUMN inventory_quantity_auto_apply TEXT;
ALTER TABLE stock_lot ADD COLUMN uom_id INTEGER REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_lot ADD COLUMN note TEXT;
ALTER TABLE stock_lot ADD COLUMN location_id INTEGER REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_lot ADD COLUMN is_scrap INTEGER CHECK(is_scrap IN(0,1));
CREATE INDEX barcode_rule_nomenclature_sequence_idx ON barcode_rule(barcode_nomenclature_id,sequence);
CREATE INDEX product_warehouse_snapshot_wh_idx ON product_warehouse_quantity_snapshot(company_id,warehouse_id);
DELETE FROM sync_cursor WHERE model IN ('barcode.nomenclature','barcode.rule','product.base.unit','res.company','pos.config','uom.uom','product.template','product.product','stock.quant','stock.lot');
PRAGMA user_version = 28;
COMMIT;
