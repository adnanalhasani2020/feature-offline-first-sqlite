-- V22: POS combinations, preparation, printers, stock and sale integration.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v22_guard (previous_version INTEGER CHECK(previous_version=21));
INSERT OR ROLLBACK INTO matjari_v22_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v22_guard;
CREATE TABLE product_combo (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, sequence INTEGER, company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, base_price TEXT, qty_max INTEGER, qty_free INTEGER, is_upsell INTEGER CHECK(is_upsell IN(0,1)), write_date TEXT
);
CREATE TABLE product_combo_item (
 id INTEGER PRIMARY KEY, combo_id INTEGER NOT NULL REFERENCES product_combo(id) DEFERRABLE INITIALLY DEFERRED, product_id INTEGER REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED,
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, lst_price TEXT, extra_price TEXT, write_date TEXT
);
CREATE TABLE pos_printer (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, printer_type TEXT, use_type TEXT,
 use_lna INTEGER CHECK(use_lna IN(0,1)), use_cashdrawer INTEGER CHECK(use_cashdrawer IN(0,1)), paper_size TEXT, timeout INTEGER,
 is_split_per_product INTEGER CHECK(is_split_per_product IN(0,1)), write_date TEXT
);
CREATE TABLE pos_prep_order (
 id INTEGER PRIMARY KEY, pos_order_id INTEGER REFERENCES pos_order(id) DEFERRABLE INITIALLY DEFERRED, uuid TEXT, write_date TEXT
);
CREATE TABLE pos_prep_line (
 id INTEGER PRIMARY KEY, prep_order_id INTEGER REFERENCES pos_prep_order(id) DEFERRABLE INITIALLY DEFERRED, pos_order_line_id INTEGER REFERENCES pos_order_line(id) DEFERRABLE INITIALLY DEFERRED,
 product_id INTEGER REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, quantity TEXT NOT NULL, cancelled TEXT, uuid TEXT,
 combo_parent_id INTEGER REFERENCES pos_prep_line(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT
);
CREATE TABLE product_attribute_custom_value (
 id INTEGER PRIMARY KEY, name TEXT, custom_product_template_attribute_value_id INTEGER NOT NULL REFERENCES product_template_attribute_value(id) DEFERRABLE INITIALLY DEFERRED,
 custom_value TEXT, pos_order_line_id INTEGER REFERENCES pos_order_line(id) DEFERRABLE INITIALLY DEFERRED, uuid TEXT, write_date TEXT
);
CREATE TABLE pos_pack_operation_lot (
 id INTEGER PRIMARY KEY, pos_order_line_id INTEGER REFERENCES pos_order_line(id) DEFERRABLE INITIALLY DEFERRED, order_id INTEGER REFERENCES pos_order(id) DEFERRABLE INITIALLY DEFERRED,
 product_id INTEGER REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, lot_name TEXT, write_date TEXT
);
CREATE TABLE stock_reference (id INTEGER PRIMARY KEY, name TEXT NOT NULL, write_date TEXT);
CREATE TABLE product_template_combo_rel (left_id INTEGER NOT NULL REFERENCES product_template(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES product_combo(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE pos_product_optional_rel (left_id INTEGER NOT NULL REFERENCES product_template(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES product_template(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE pos_config_printer_rel (left_id INTEGER NOT NULL REFERENCES pos_config(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES pos_printer(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE pos_config_receipt_printer_rel (left_id INTEGER NOT NULL REFERENCES pos_config(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES pos_printer(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE printer_category_rel (left_id INTEGER NOT NULL REFERENCES pos_printer(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES pos_category(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE pos_prep_line_product_template_attribute_value_rel (left_id INTEGER NOT NULL REFERENCES pos_prep_line(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES product_template_attribute_value(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE stock_reference_pos_order_rel (left_id INTEGER NOT NULL REFERENCES stock_reference(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES pos_order(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE stock_reference_move_rel (left_id INTEGER NOT NULL REFERENCES stock_reference(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES stock_move(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE pos_config_supervised_employee_rel (left_id INTEGER NOT NULL REFERENCES pos_config(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES hr_employee(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE pos_config_restrictive_employee_rel (left_id INTEGER NOT NULL REFERENCES pos_config(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES hr_employee(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE pos_config_cashier_employee_rel (left_id INTEGER NOT NULL REFERENCES pos_config(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES hr_employee(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE pos_config_manager_employee_rel (left_id INTEGER NOT NULL REFERENCES pos_config(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES hr_employee(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
ALTER TABLE pos_config ADD COLUMN use_order_printer INTEGER CHECK(use_order_printer IN(0,1));
ALTER TABLE pos_config ADD COLUMN other_devices INTEGER CHECK(other_devices IN(0,1));
ALTER TABLE pos_config ADD COLUMN preparation_devices INTEGER CHECK(preparation_devices IN(0,1));
ALTER TABLE pos_config ADD COLUMN picking_type_id INTEGER REFERENCES stock_picking_type(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE pos_config ADD COLUMN warehouse_id INTEGER REFERENCES stock_warehouse(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE pos_config ADD COLUMN route_id INTEGER REFERENCES stock_route(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE pos_config ADD COLUMN ship_later INTEGER CHECK(ship_later IN(0,1));
ALTER TABLE pos_config ADD COLUMN picking_policy TEXT;
ALTER TABLE pos_config ADD COLUMN iface_discount INTEGER CHECK(iface_discount IN(0,1));
ALTER TABLE pos_config ADD COLUMN discount_pc TEXT;
ALTER TABLE pos_config ADD COLUMN discount_product_id INTEGER REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE pos_order ADD COLUMN employee_id INTEGER REFERENCES hr_employee(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE pos_order ADD COLUMN cashier TEXT;
ALTER TABLE pos_order ADD COLUMN crm_team_id INTEGER REFERENCES crm_team(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE pos_order ADD COLUMN sale_order_count INTEGER;
ALTER TABLE pos_order ADD COLUMN picking_count INTEGER;
ALTER TABLE pos_order ADD COLUMN failed_pickings INTEGER CHECK(failed_pickings IN(0,1));
ALTER TABLE pos_order ADD COLUMN picking_type_id INTEGER REFERENCES stock_picking_type(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE pos_order ADD COLUMN shipping_date TEXT;
ALTER TABLE pos_order_line ADD COLUMN combo_parent_id INTEGER REFERENCES pos_order_line(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE pos_order_line ADD COLUMN combo_item_id INTEGER REFERENCES product_combo_item(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE pos_order_line ADD COLUMN is_edited INTEGER CHECK(is_edited IN(0,1));
ALTER TABLE pos_order_line ADD COLUMN sale_order_origin_id INTEGER REFERENCES sale_order(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE pos_order_line ADD COLUMN sale_order_line_id INTEGER REFERENCES sale_order_line(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE pos_order_line ADD COLUMN down_payment_details TEXT;
ALTER TABLE pos_order_line ADD COLUMN qty_delivered TEXT;
ALTER TABLE stock_picking ADD COLUMN pos_session_id INTEGER REFERENCES pos_session(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_picking ADD COLUMN pos_order_id INTEGER REFERENCES pos_order(id) DEFERRABLE INITIALLY DEFERRED;
CREATE INDEX pos_lot_line_idx ON pos_pack_operation_lot(pos_order_line_id);
CREATE INDEX pos_prep_order_idx ON pos_prep_line(prep_order_id);
CREATE INDEX stock_picking_pos_order_idx ON stock_picking(pos_order_id);
DELETE FROM sync_cursor WHERE model IN ('product.combo','product.combo.item','product.template','pos.printer','pos.prep.order','pos.prep.line','product.attribute.custom.value','pos.pack.operation.lot','stock.reference','stock.move','stock.picking','pos.config','pos.order','pos.order.line');
PRAGMA user_version = 22;
COMMIT;
