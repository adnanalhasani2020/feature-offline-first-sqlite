-- V24: electronic payment metadata and transaction snapshots.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v24_guard (previous_version INTEGER CHECK(previous_version=23));
INSERT OR ROLLBACK INTO matjari_v24_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v24_guard;
CREATE TABLE payment_provider (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, code TEXT, is_live INTEGER CHECK(is_live IN(0,1)), is_published INTEGER CHECK(is_published IN(0,1)),
 active INTEGER CHECK(active IN(0,1)), sequence INTEGER, company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, main_currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
 minimum_amount TEXT, maximum_amount TEXT, journal_id INTEGER REFERENCES account_journal(id) DEFERRABLE INITIALLY DEFERRED, module_id INTEGER REFERENCES ir_module_module(id) DEFERRABLE INITIALLY DEFERRED,
 support_tokenization INTEGER CHECK(support_tokenization IN(0,1)), support_express_checkout INTEGER CHECK(support_express_checkout IN(0,1)),
 support_manual_capture TEXT, support_refund TEXT, allow_tokenization INTEGER CHECK(allow_tokenization IN(0,1)),
 allow_express_checkout INTEGER CHECK(allow_express_checkout IN(0,1)), capture_manually INTEGER CHECK(capture_manually IN(0,1)), write_date TEXT
);
CREATE TABLE payment_method (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, code TEXT NOT NULL, sequence INTEGER, provider_id INTEGER NOT NULL REFERENCES payment_provider(id) DEFERRABLE INITIALLY DEFERRED,
 primary_payment_method_id INTEGER REFERENCES payment_method(id) DEFERRABLE INITIALLY DEFERRED, active INTEGER CHECK(active IN(0,1)), is_primary INTEGER CHECK(is_primary IN(0,1)),
 support_tokenization INTEGER CHECK(support_tokenization IN(0,1)), support_express_checkout INTEGER CHECK(support_express_checkout IN(0,1)),
 support_manual_capture TEXT, support_refund TEXT, allow_amount_selection INTEGER CHECK(allow_amount_selection IN(0,1)), write_date TEXT,
 UNIQUE(provider_id,code)
);
CREATE TABLE payment_transaction (
 id INTEGER PRIMARY KEY, provider_id INTEGER NOT NULL REFERENCES payment_provider(id) DEFERRABLE INITIALLY DEFERRED, company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 payment_method_id INTEGER NOT NULL REFERENCES payment_method(id) DEFERRABLE INITIALLY DEFERRED, primary_payment_method_id INTEGER REFERENCES payment_method(id) DEFERRABLE INITIALLY DEFERRED,
 reference TEXT NOT NULL UNIQUE, amount TEXT NOT NULL, currency_id INTEGER NOT NULL REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
 state TEXT NOT NULL CHECK(state IN('draft','pending','authorized','done','cancel','error')),
 last_state_change TEXT, operation TEXT, is_live INTEGER CHECK(is_live IN(0,1)), source_transaction_id INTEGER REFERENCES payment_transaction(id) DEFERRABLE INITIALLY DEFERRED,
 is_post_processed INTEGER CHECK(is_post_processed IN(0,1)), partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, payment_id INTEGER REFERENCES account_payment(id) DEFERRABLE INITIALLY DEFERRED,
 refunds_count INTEGER, child_transaction_count INTEGER, write_date TEXT, fetched_at TEXT NOT NULL
);
CREATE TABLE payment_currency_rel (left_id INTEGER NOT NULL REFERENCES payment_provider(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE payment_country_rel (left_id INTEGER NOT NULL REFERENCES payment_provider(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES res_country(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE payment_provider_pricelist_rel (left_id INTEGER NOT NULL REFERENCES payment_provider(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES product_pricelist(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE payment_method_country_rel (left_id INTEGER NOT NULL REFERENCES payment_method(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES res_country(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE payment_method_currency_rel (left_id INTEGER NOT NULL REFERENCES payment_method(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE account_invoice_transaction_rel (left_id INTEGER NOT NULL REFERENCES payment_transaction(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES account_move(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE sale_order_transaction_rel (left_id INTEGER NOT NULL REFERENCES payment_transaction(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES sale_order(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE INDEX payment_transaction_company_state_idx ON payment_transaction(company_id,state,last_state_change);
CREATE INDEX payment_transaction_source_idx ON payment_transaction(source_transaction_id);
CREATE INDEX payment_transaction_partner_idx ON payment_transaction(partner_id);
DELETE FROM sync_cursor WHERE model IN ('payment.provider','payment.method','payment.transaction');
PRAGMA user_version = 24;
COMMIT;
