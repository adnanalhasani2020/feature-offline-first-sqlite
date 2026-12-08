-- V9: company-dependent partner settings, replenishment and package snapshots.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v9_guard (previous_version INTEGER CHECK(previous_version=8));
INSERT OR ROLLBACK INTO matjari_v9_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v9_guard;
CREATE TABLE res_partner_company_settings (
 partner_id INTEGER NOT NULL REFERENCES res_partner(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 barcode TEXT, credit_limit TEXT,
 property_account_payable_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED,
 property_account_receivable_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED,
 property_inbound_payment_method_line_id INTEGER REFERENCES account_payment_method_line(id) DEFERRABLE INITIALLY DEFERRED,
 property_outbound_payment_method_line_id INTEGER REFERENCES account_payment_method_line(id) DEFERRABLE INITIALLY DEFERRED,
 fetched_at TEXT NOT NULL,
 PRIMARY KEY(partner_id,company_id)
);
CREATE INDEX partner_company_barcode_idx ON res_partner_company_settings(company_id,barcode);
ALTER TABLE res_partner ADD COLUMN type TEXT;
ALTER TABLE res_partner ADD COLUMN website TEXT;
ALTER TABLE res_partner ADD COLUMN comment TEXT;
CREATE TABLE stock_warehouse_orderpoint (
 id INTEGER PRIMARY KEY,
 company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 product_id INTEGER NOT NULL REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED,
 location_id INTEGER NOT NULL REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED,
 warehouse_id INTEGER NOT NULL REFERENCES stock_warehouse(id) DEFERRABLE INITIALLY DEFERRED,
 active INTEGER CHECK(active IN(0,1)), trigger TEXT CHECK(trigger IN('auto','manual')),
 product_min_qty TEXT, product_max_qty TEXT,
 qty_on_hand TEXT, qty_forecast TEXT, qty_to_order TEXT,
 qty_to_order_computed TEXT, qty_to_order_manual TEXT, lead_days TEXT,
 route_id INTEGER, write_date TEXT, fetched_at TEXT NOT NULL
);
CREATE INDEX orderpoint_company_product_idx ON stock_warehouse_orderpoint(company_id,product_id,location_id);
CREATE TABLE stock_package_type (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL,
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 barcode TEXT, sequence INTEGER, height TEXT, width TEXT, packaging_length TEXT,
 base_weight TEXT, max_weight TEXT, weight_uom_name TEXT, length_uom_name TEXT, write_date TEXT
);
ALTER TABLE stock_package ADD COLUMN package_type_id INTEGER REFERENCES stock_package_type(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_package ADD COLUMN shipping_weight TEXT;
ALTER TABLE stock_package ADD COLUMN pack_date TEXT;
ALTER TABLE stock_picking_type ADD COLUMN reservation_method TEXT;
ALTER TABLE stock_picking_type ADD COLUMN reservation_days_before INTEGER;
ALTER TABLE stock_picking_type ADD COLUMN reservation_days_before_priority INTEGER;
ALTER TABLE stock_picking_type ADD COLUMN create_backorder TEXT;
ALTER TABLE stock_picking_type ADD COLUMN barcode TEXT;
DELETE FROM sync_cursor WHERE model IN ('res.partner','stock.package','stock.picking.type','stock.warehouse.orderpoint','stock.package.type');
PRAGMA user_version = 9;
COMMIT;
