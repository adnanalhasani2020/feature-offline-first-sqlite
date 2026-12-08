-- V11: POS server snapshots and optional product_expiry fields.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v11_guard (previous_version INTEGER CHECK(previous_version=10));
INSERT OR ROLLBACK INTO matjari_v11_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v11_guard;
CREATE TABLE pos_config (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 active INTEGER CHECK(active IN(0,1)), currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
 journal_id INTEGER REFERENCES account_journal(id) DEFERRABLE INITIALLY DEFERRED, pricelist_id INTEGER REFERENCES product_pricelist(id) DEFERRABLE INITIALLY DEFERRED, uuid TEXT, write_date TEXT
);
CREATE TABLE pos_payment_method (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 active INTEGER CHECK(active IN(0,1)), sequence INTEGER,
 journal_id INTEGER REFERENCES account_journal(id) DEFERRABLE INITIALLY DEFERRED, outstanding_account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED,
 receivable_account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED, type TEXT, write_date TEXT
);
CREATE TABLE pos_config_payment_method_rel (
 config_id INTEGER NOT NULL REFERENCES pos_config(id) DEFERRABLE INITIALLY DEFERRED, payment_method_id INTEGER NOT NULL REFERENCES pos_payment_method(id) DEFERRABLE INITIALLY DEFERRED,
 PRIMARY KEY(config_id,payment_method_id)
);
CREATE TABLE pos_session (
 id INTEGER PRIMARY KEY, config_id INTEGER NOT NULL REFERENCES pos_config(id) DEFERRABLE INITIALLY DEFERRED, company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, user_id INTEGER, name TEXT,
 state TEXT CHECK(state IN('opening_control','opened','closing_control','closed')),
 start_at TEXT, stop_at TEXT, opening_notes TEXT, closing_notes TEXT, write_date TEXT
);
CREATE TABLE pos_order (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 session_id INTEGER REFERENCES pos_session(id) DEFERRABLE INITIALLY DEFERRED, config_id INTEGER REFERENCES pos_config(id) DEFERRABLE INITIALLY DEFERRED, partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
 currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, pricelist_id INTEGER REFERENCES product_pricelist(id) DEFERRABLE INITIALLY DEFERRED,
 fiscal_position_id INTEGER REFERENCES account_fiscal_position(id) DEFERRABLE INITIALLY DEFERRED, account_move INTEGER REFERENCES account_move(id) DEFERRABLE INITIALLY DEFERRED,
 user_id INTEGER, date_order TEXT, state TEXT CHECK(state IN('draft','cancel','paid','done')),
 amount_tax TEXT, amount_total TEXT, amount_paid TEXT, amount_return TEXT, currency_rate TEXT,
 pos_reference TEXT, sequence_number INTEGER, uuid TEXT, write_date TEXT
);
CREATE INDEX pos_order_company_date_idx ON pos_order(company_id,date_order);
CREATE INDEX pos_order_session_idx ON pos_order(session_id);
CREATE TABLE pos_order_line (
 id INTEGER PRIMARY KEY, order_id INTEGER NOT NULL REFERENCES pos_order(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 product_id INTEGER NOT NULL REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, name TEXT NOT NULL, full_product_name TEXT,
 qty TEXT, price_unit TEXT, discount TEXT, price_subtotal TEXT, price_subtotal_incl TEXT,
 refunded_orderline_id INTEGER REFERENCES pos_order_line(id) DEFERRABLE INITIALLY DEFERRED, uuid TEXT, write_date TEXT
);
CREATE INDEX pos_order_line_order_idx ON pos_order_line(order_id);
CREATE TABLE account_tax_pos_order_line_rel (
 pos_order_line_id INTEGER NOT NULL REFERENCES pos_order_line(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 account_tax_id INTEGER NOT NULL REFERENCES account_tax(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(pos_order_line_id,account_tax_id)
);
CREATE TABLE pos_payment (
 id INTEGER PRIMARY KEY, pos_order_id INTEGER NOT NULL REFERENCES pos_order(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 payment_method_id INTEGER NOT NULL REFERENCES pos_payment_method(id) DEFERRABLE INITIALLY DEFERRED, currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
 name TEXT, amount TEXT NOT NULL, payment_date TEXT, uuid TEXT, write_date TEXT
);
CREATE INDEX pos_payment_order_idx ON pos_payment(pos_order_id);
CREATE TABLE pos_category (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, parent_id INTEGER REFERENCES pos_category(id) DEFERRABLE INITIALLY DEFERRED,
 sequence INTEGER, color INTEGER, write_date TEXT
);
CREATE TABLE product_template_pos_category_rel (
 product_tmpl_id INTEGER NOT NULL REFERENCES product_template(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 pos_category_id INTEGER NOT NULL REFERENCES pos_category(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(product_tmpl_id,pos_category_id)
);
ALTER TABLE product_template ADD COLUMN available_in_pos INTEGER CHECK(available_in_pos IN(0,1));
ALTER TABLE product_template ADD COLUMN use_expiration_date INTEGER CHECK(use_expiration_date IN(0,1));
ALTER TABLE product_template ADD COLUMN expiration_time INTEGER;
ALTER TABLE product_template ADD COLUMN use_time INTEGER;
ALTER TABLE product_template ADD COLUMN removal_time INTEGER;
ALTER TABLE product_template ADD COLUMN alert_time INTEGER;
ALTER TABLE stock_lot ADD COLUMN expiration_date TEXT;
ALTER TABLE stock_lot ADD COLUMN use_date TEXT;
ALTER TABLE stock_lot ADD COLUMN removal_date TEXT;
ALTER TABLE stock_lot ADD COLUMN alert_date TEXT;
CREATE INDEX stock_lot_expiry_idx ON stock_lot(product_id,expiration_date);
DELETE FROM sync_cursor WHERE model IN ('product.template','stock.lot','pos.config','pos.payment.method','pos.session','pos.order','pos.order.line','pos.payment','pos.category');
PRAGMA user_version = 11;
COMMIT;
