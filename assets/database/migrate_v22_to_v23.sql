-- V23: native website commerce and delivery projections.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v23_guard (previous_version INTEGER CHECK(previous_version=22));
INSERT OR ROLLBACK INTO matjari_v23_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v23_guard;
CREATE TABLE website (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, sequence INTEGER, domain TEXT, company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 salesperson_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, salesteam_id INTEGER REFERENCES crm_team(id) DEFERRABLE INITIALLY DEFERRED, journal_id INTEGER REFERENCES account_journal(id) DEFERRABLE INITIALLY DEFERRED,
 pricelist_id INTEGER REFERENCES product_pricelist(id) DEFERRABLE INITIALLY DEFERRED, currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, account_on_checkout TEXT,
 ecommerce_access TEXT, tax_display TEXT, prevent_sale INTEGER CHECK(prevent_sale IN(0,1)), prevent_sale_for TEXT,
 cart_abandoned_delay TEXT, send_abandoned_cart_followup INTEGER CHECK(send_abandoned_cart_followup IN(0,1)),
 show_product_reference_price INTEGER CHECK(show_product_reference_price IN(0,1)), write_date TEXT
);
CREATE TABLE product_ribbon (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, sequence INTEGER, bg_color TEXT, text_color TEXT, position TEXT, write_date TEXT
);
CREATE TABLE product_public_category (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, sequence INTEGER, parent_id INTEGER REFERENCES product_public_category(id) DEFERRABLE INITIALLY DEFERRED,
 parent_path TEXT, website_id INTEGER REFERENCES website(id) DEFERRABLE INITIALLY DEFERRED, is_published INTEGER CHECK(is_published IN(0,1)), not_in_shop INTEGER CHECK(not_in_shop IN(0,1)),
 website_description TEXT, website_footer TEXT, write_date TEXT
);
CREATE TABLE delivery_carrier (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, active INTEGER CHECK(active IN(0,1)), sequence INTEGER, delivery_type TEXT,
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, product_id INTEGER NOT NULL REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
 integration_level TEXT, invoice_policy TEXT, allow_cash_on_delivery INTEGER CHECK(allow_cash_on_delivery IN(0,1)),
 supports_cash_on_delivery INTEGER CHECK(supports_cash_on_delivery IN(0,1)), max_weight TEXT, weight_uom_name TEXT,
 max_volume TEXT, volume_uom_name TEXT, carrier_description TEXT, margin TEXT, fixed_margin TEXT,
 free_over INTEGER CHECK(free_over IN(0,1)), amount TEXT, fixed_price TEXT, website_id INTEGER REFERENCES website(id) DEFERRABLE INITIALLY DEFERRED, is_published INTEGER CHECK(is_published IN(0,1)), write_date TEXT
);
CREATE TABLE delivery_price_rule (
 id INTEGER PRIMARY KEY, name TEXT, sequence INTEGER, carrier_id INTEGER NOT NULL REFERENCES delivery_carrier(id) DEFERRABLE INITIALLY DEFERRED, currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
 variable TEXT, operator TEXT, max_value TEXT, list_base_price TEXT, list_price TEXT, variable_factor TEXT, write_date TEXT
);
CREATE TABLE delivery_zip_prefix (id INTEGER PRIMARY KEY, name TEXT NOT NULL, write_date TEXT);
CREATE TABLE product_public_category_product_template_rel (left_id INTEGER NOT NULL REFERENCES product_public_category(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES product_template(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE product_alternative_rel (left_id INTEGER NOT NULL REFERENCES product_template(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES product_template(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE product_accessory_rel (left_id INTEGER NOT NULL REFERENCES product_template(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE delivery_carrier_country_rel (left_id INTEGER NOT NULL REFERENCES delivery_carrier(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES res_country(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE delivery_carrier_state_rel (left_id INTEGER NOT NULL REFERENCES delivery_carrier(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES res_country_state(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE delivery_carrier_zip_prefix_rel (left_id INTEGER NOT NULL REFERENCES delivery_carrier(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES delivery_zip_prefix(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE delivery_carrier_must_have_tag_rel (left_id INTEGER NOT NULL REFERENCES delivery_carrier(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES product_tag(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE delivery_carrier_excluded_tag_rel (left_id INTEGER NOT NULL REFERENCES delivery_carrier(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES product_tag(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
ALTER TABLE product_template ADD COLUMN website_id INTEGER REFERENCES website(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE product_template ADD COLUMN website_ribbon_id INTEGER REFERENCES product_ribbon(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE product_template ADD COLUMN website_description TEXT;
ALTER TABLE product_template ADD COLUMN description_ecommerce TEXT;
ALTER TABLE product_template ADD COLUMN website_size_x INTEGER;
ALTER TABLE product_template ADD COLUMN website_size_y INTEGER;
ALTER TABLE product_template ADD COLUMN website_sequence INTEGER;
ALTER TABLE product_template ADD COLUMN minimum_quantity INTEGER;
ALTER TABLE product_template ADD COLUMN is_published INTEGER CHECK(is_published IN(0,1));
ALTER TABLE product_template ADD COLUMN publish_date TEXT;
ALTER TABLE product_template ADD COLUMN compare_list_price TEXT;
ALTER TABLE product_template ADD COLUMN allow_out_of_stock_order INTEGER CHECK(allow_out_of_stock_order IN(0,1));
ALTER TABLE product_template ADD COLUMN available_threshold TEXT;
ALTER TABLE product_template ADD COLUMN show_availability INTEGER CHECK(show_availability IN(0,1));
ALTER TABLE product_template ADD COLUMN out_of_stock_message TEXT;
ALTER TABLE product_pricelist ADD COLUMN website_id INTEGER REFERENCES website(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE product_pricelist ADD COLUMN selectable INTEGER CHECK(selectable IN(0,1));
ALTER TABLE product_pricelist ADD COLUMN tax_display TEXT;
ALTER TABLE product_tag ADD COLUMN website_id INTEGER REFERENCES website(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE sale_order ADD COLUMN website_id INTEGER REFERENCES website(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE sale_order ADD COLUMN assigned_website_id INTEGER REFERENCES website(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE sale_order ADD COLUMN cart_recovery_email_sent INTEGER CHECK(cart_recovery_email_sent IN(0,1));
ALTER TABLE sale_order ADD COLUMN amount_delivery TEXT;
ALTER TABLE sale_order ADD COLUMN cart_quantity INTEGER;
ALTER TABLE sale_order ADD COLUMN only_services INTEGER CHECK(only_services IN(0,1));
ALTER TABLE sale_order ADD COLUMN is_abandoned_cart INTEGER CHECK(is_abandoned_cart IN(0,1));
ALTER TABLE sale_order ADD COLUMN is_rating_email_sent INTEGER CHECK(is_rating_email_sent IN(0,1));
ALTER TABLE sale_order ADD COLUMN carrier_id INTEGER REFERENCES delivery_carrier(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE sale_order ADD COLUMN delivery_message TEXT;
ALTER TABLE sale_order ADD COLUMN delivery_set INTEGER CHECK(delivery_set IN(0,1));
ALTER TABLE sale_order ADD COLUMN recompute_delivery_price INTEGER CHECK(recompute_delivery_price IN(0,1));
ALTER TABLE sale_order ADD COLUMN shipping_weight TEXT;
ALTER TABLE sale_order_line ADD COLUMN is_delivery INTEGER CHECK(is_delivery IN(0,1));
ALTER TABLE sale_order_line ADD COLUMN product_qty TEXT;
ALTER TABLE sale_order_line ADD COLUMN is_donation INTEGER CHECK(is_donation IN(0,1));
ALTER TABLE stock_picking ADD COLUMN carrier_id INTEGER REFERENCES delivery_carrier(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_picking ADD COLUMN carrier_price TEXT;
ALTER TABLE stock_picking ADD COLUMN carrier_tracking_ref TEXT;
ALTER TABLE stock_picking ADD COLUMN weight TEXT;
ALTER TABLE stock_picking ADD COLUMN weight_uom_name TEXT;
ALTER TABLE stock_picking ADD COLUMN is_return_picking INTEGER CHECK(is_return_picking IN(0,1));
CREATE INDEX sale_order_website_idx ON sale_order(website_id,date_order);
CREATE INDEX delivery_rule_carrier_idx ON delivery_price_rule(carrier_id,sequence);
CREATE INDEX product_template_website_idx ON product_template(website_id,is_published);
DELETE FROM sync_cursor WHERE model IN ('website','product.ribbon','product.public.category','delivery.carrier','delivery.price.rule','delivery.zip.prefix','product.template','product.pricelist','product.tag','sale.order','sale.order.line','stock.picking');
PRAGMA user_version = 23;
COMMIT;
