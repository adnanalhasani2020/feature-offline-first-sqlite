-- V10: Odoo 20 route, partner tags, company accounting and offline image snapshots.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v10_guard (previous_version INTEGER CHECK(previous_version=9));
INSERT OR ROLLBACK INTO matjari_v10_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v10_guard;

CREATE TABLE stock_route (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, active INTEGER CHECK(active IN(0,1)),
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, sequence INTEGER,
 product_selectable INTEGER CHECK(product_selectable IN(0,1)),
 product_categ_selectable INTEGER CHECK(product_categ_selectable IN(0,1)),
 warehouse_selectable INTEGER CHECK(warehouse_selectable IN(0,1)),
 package_type_selectable INTEGER CHECK(package_type_selectable IN(0,1)),
 supplied_wh_id INTEGER REFERENCES stock_warehouse(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT
);
CREATE TABLE stock_rule (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, active INTEGER CHECK(active IN(0,1)),
 route_id INTEGER NOT NULL REFERENCES stock_route(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, sequence INTEGER, action TEXT,
 location_src_id INTEGER REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED,
 location_dest_id INTEGER NOT NULL REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED,
 picking_type_id INTEGER NOT NULL REFERENCES stock_picking_type(id) DEFERRABLE INITIALLY DEFERRED,
 warehouse_id INTEGER REFERENCES stock_warehouse(id) DEFERRABLE INITIALLY DEFERRED, procure_method TEXT, delay INTEGER,
 propagate_cancel INTEGER CHECK(propagate_cancel IN(0,1)), write_date TEXT
);
CREATE INDEX stock_rule_route_idx ON stock_rule(route_id,sequence);
CREATE TABLE stock_route_product (route_id INTEGER NOT NULL REFERENCES stock_route(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED, product_id INTEGER NOT NULL REFERENCES product_template(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(route_id,product_id));
CREATE TABLE stock_route_categ (route_id INTEGER NOT NULL REFERENCES stock_route(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED, categ_id INTEGER NOT NULL REFERENCES product_category(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(route_id,categ_id));
CREATE TABLE stock_route_warehouse (route_id INTEGER NOT NULL REFERENCES stock_route(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED, warehouse_id INTEGER NOT NULL REFERENCES stock_warehouse(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(route_id,warehouse_id));
CREATE INDEX orderpoint_route_idx ON stock_warehouse_orderpoint(route_id);
CREATE TABLE res_partner_category (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, color INTEGER,
 parent_id INTEGER REFERENCES res_partner_category(id) DEFERRABLE INITIALLY DEFERRED, active INTEGER CHECK(active IN(0,1)), parent_path TEXT, write_date TEXT
);
CREATE TABLE res_partner_res_partner_category_rel (
 partner_id INTEGER NOT NULL REFERENCES res_partner(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 category_id INTEGER NOT NULL REFERENCES res_partner_category(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 PRIMARY KEY(partner_id,category_id)
);
CREATE TABLE product_category_company_settings (
 category_id INTEGER NOT NULL REFERENCES product_category(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 property_account_income_categ_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED,
 property_account_expense_categ_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED,
 property_stock_valuation_account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED,
 property_stock_journal INTEGER REFERENCES account_journal(id) DEFERRABLE INITIALLY DEFERRED,
 property_price_difference_account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED,
 property_valuation TEXT, property_cost_method TEXT, fetched_at TEXT NOT NULL,
 PRIMARY KEY(category_id,company_id)
);
CREATE TABLE product_template_company_settings (
 product_tmpl_id INTEGER NOT NULL REFERENCES product_template(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 property_account_income_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED,
 property_account_expense_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED,
 fetched_at TEXT NOT NULL, PRIMARY KEY(product_tmpl_id,company_id)
);
-- Local cache of one resized Odoo image per record; absence of row means not fetched.
CREATE TABLE product_template_image_cache (
 product_tmpl_id INTEGER PRIMARY KEY REFERENCES product_template(id) ON DELETE CASCADE,
 image_512 BLOB, fetched_at TEXT NOT NULL, source_write_date TEXT
);
CREATE TABLE product_product_image_cache (
 product_id INTEGER PRIMARY KEY REFERENCES product_product(id) ON DELETE CASCADE,
 image_512 BLOB, fetched_at TEXT NOT NULL, source_write_date TEXT
);
DELETE FROM sync_cursor WHERE model IN ('stock.route','stock.rule','stock.warehouse.orderpoint','res.partner','res.partner.category','product.category','product.template','product.product');
PRAGMA user_version = 10;
COMMIT;
