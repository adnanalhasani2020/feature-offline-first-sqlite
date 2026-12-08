-- V18: analytic accounting, server-authoritative snapshots.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v18_guard (previous_version INTEGER CHECK(previous_version=17));
INSERT OR ROLLBACK INTO matjari_v18_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v18_guard;
CREATE TABLE account_analytic_plan (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, description TEXT, parent_id INTEGER REFERENCES account_analytic_plan(id) DEFERRABLE INITIALLY DEFERRED,
 root_id INTEGER REFERENCES account_analytic_plan(id) DEFERRABLE INITIALLY DEFERRED, parent_path TEXT, complete_name TEXT, color INTEGER, sequence INTEGER, write_date TEXT
);
CREATE TABLE analytic_plan_company_settings (
 plan_id INTEGER NOT NULL REFERENCES account_analytic_plan(id) DEFERRABLE INITIALLY DEFERRED,
 company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 default_applicability TEXT CHECK(default_applicability IN('optional','mandatory','unavailable')),
 fetched_at TEXT NOT NULL, PRIMARY KEY(plan_id,company_id)
);
CREATE TABLE account_analytic_account (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, code TEXT, active INTEGER CHECK(active IN(0,1)),
 plan_id INTEGER NOT NULL REFERENCES account_analytic_plan(id) DEFERRABLE INITIALLY DEFERRED,
 root_plan_id INTEGER REFERENCES account_analytic_plan(id) DEFERRABLE INITIALLY DEFERRED, company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, color INTEGER, write_date TEXT
);
CREATE TABLE account_analytic_applicability (
 id INTEGER PRIMARY KEY, analytic_plan_id INTEGER REFERENCES account_analytic_plan(id) DEFERRABLE INITIALLY DEFERRED, business_domain TEXT,
 applicability TEXT CHECK(applicability IN('optional','mandatory','unavailable')),
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, account_prefix TEXT, product_categ_id INTEGER REFERENCES product_category(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT
);
CREATE TABLE account_analytic_distribution_model (
 id INTEGER PRIMARY KEY, sequence INTEGER, partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, partner_category_id INTEGER REFERENCES res_partner_category(id) DEFERRABLE INITIALLY DEFERRED,
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, account_prefix TEXT, product_id INTEGER REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED,
 product_categ_id INTEGER REFERENCES product_category(id) DEFERRABLE INITIALLY DEFERRED, analytic_distribution TEXT NOT NULL, write_date TEXT
);
CREATE TABLE account_analytic_line (
 id INTEGER PRIMARY KEY, name TEXT, date TEXT NOT NULL, amount TEXT NOT NULL, unit_amount TEXT,
 product_uom_id INTEGER REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED, partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, user_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED,
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, category TEXT,
 account_id INTEGER REFERENCES account_analytic_account(id) DEFERRABLE INITIALLY DEFERRED, product_id INTEGER REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED,
 general_account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED, move_line_id INTEGER REFERENCES account_move_line(id) DEFERRABLE INITIALLY DEFERRED,
 code TEXT, analytic_distribution TEXT, write_date TEXT
);
CREATE INDEX analytic_line_company_date_idx ON account_analytic_line(company_id,date);
CREATE INDEX analytic_line_move_idx ON account_analytic_line(move_line_id);
-- Normalized projection of dynamically generated plan fields, not a server table.
CREATE TABLE analytic_line_plan_account (
 line_id INTEGER NOT NULL REFERENCES account_analytic_line(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 plan_id INTEGER NOT NULL REFERENCES account_analytic_plan(id) DEFERRABLE INITIALLY DEFERRED,
 account_id INTEGER NOT NULL REFERENCES account_analytic_account(id) DEFERRABLE INITIALLY DEFERRED,
 PRIMARY KEY(line_id,plan_id)
);
CREATE TABLE analytic_account_balance_snapshot (
 account_id INTEGER NOT NULL REFERENCES account_analytic_account(id) DEFERRABLE INITIALLY DEFERRED,
 company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, scope_key TEXT NOT NULL, balance TEXT, debit TEXT, credit TEXT,
 fetched_at TEXT NOT NULL, PRIMARY KEY(account_id,company_id,scope_key)
);
ALTER TABLE sale_order_line ADD COLUMN analytic_distribution TEXT;
ALTER TABLE purchase_order_line ADD COLUMN analytic_distribution TEXT;
ALTER TABLE account_move_line ADD COLUMN analytic_distribution TEXT;
ALTER TABLE account_move_line ADD COLUMN has_invalid_analytics INTEGER CHECK(has_invalid_analytics IN(0,1));
DELETE FROM sync_cursor WHERE model IN ('account.analytic.plan','account.analytic.account','account.analytic.applicability','account.analytic.distribution.model','account.analytic.line','sale.order.line','purchase.order.line','account.move.line');
PRAGMA user_version = 18;
COMMIT;
