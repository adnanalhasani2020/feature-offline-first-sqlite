-- V15: bank statement and cash register snapshots.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v15_guard (previous_version INTEGER CHECK(previous_version=14));
INSERT OR ROLLBACK INTO matjari_v15_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v15_guard;
CREATE TABLE res_partner_bank (
 id INTEGER PRIMARY KEY, partner_id INTEGER NOT NULL REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 active INTEGER CHECK(active IN(0,1)), account_type TEXT, holder_name TEXT, bank_name TEXT,
 bank_bic TEXT, country_id INTEGER REFERENCES res_country(id) DEFERRABLE INITIALLY DEFERRED, sequence INTEGER, write_date TEXT
);
CREATE TABLE account_bank_statement (
 id INTEGER PRIMARY KEY, name TEXT, reference TEXT, date TEXT, first_line_index TEXT,
 balance_start TEXT, balance_end TEXT, balance_end_real TEXT,
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, journal_id INTEGER REFERENCES account_journal(id) DEFERRABLE INITIALLY DEFERRED,
 is_complete INTEGER CHECK(is_complete IN(0,1)), is_valid INTEGER CHECK(is_valid IN(0,1)),
 is_statement_posted INTEGER CHECK(is_statement_posted IN(0,1)), problem_description TEXT,
 write_date TEXT, fetched_at TEXT NOT NULL
);
CREATE INDEX statement_journal_date_idx ON account_bank_statement(journal_id,date);
CREATE TABLE account_bank_statement_line (
 id INTEGER PRIMARY KEY, move_id INTEGER NOT NULL REFERENCES account_move(id) DEFERRABLE INITIALLY DEFERRED, journal_id INTEGER NOT NULL REFERENCES account_journal(id) DEFERRABLE INITIALLY DEFERRED,
 company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, statement_id INTEGER REFERENCES account_bank_statement(id) DEFERRABLE INITIALLY DEFERRED, partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
 sequence INTEGER, partner_name TEXT, transaction_type TEXT, payment_ref TEXT,
 currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, amount TEXT, running_balance TEXT,
 foreign_currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, amount_currency TEXT, amount_residual TEXT,
 internal_index TEXT, is_reconciled INTEGER CHECK(is_reconciled IN(0,1)), pos_session_id INTEGER REFERENCES pos_session(id) DEFERRABLE INITIALLY DEFERRED,
 write_date TEXT, fetched_at TEXT NOT NULL
);
CREATE INDEX statement_line_journal_idx ON account_bank_statement_line(company_id,journal_id,internal_index);
CREATE INDEX statement_line_statement_idx ON account_bank_statement_line(statement_id);
CREATE TABLE account_payment_account_bank_statement_line_rel (
 payment_id INTEGER NOT NULL REFERENCES account_payment(id) DEFERRABLE INITIALLY DEFERRED, statement_line_id INTEGER NOT NULL REFERENCES account_bank_statement_line(id) DEFERRABLE INITIALLY DEFERRED,
 PRIMARY KEY(payment_id,statement_line_id)
);
CREATE TABLE account_bank_statement_attachment_rel (
 statement_id INTEGER NOT NULL REFERENCES account_bank_statement(id) DEFERRABLE INITIALLY DEFERRED, attachment_id INTEGER NOT NULL REFERENCES ir_attachment(id) DEFERRABLE INITIALLY DEFERRED,
 PRIMARY KEY(statement_id,attachment_id)
);
CREATE TABLE account_reconcile_model (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, active INTEGER CHECK(active IN(0,1)),
 sequence INTEGER, trigger TEXT, rule_type TEXT, match_amount TEXT, match_amount_min TEXT, match_amount_max TEXT,
 match_label TEXT, match_label_param TEXT, mapped_partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, payment_tolerance TEXT,
 payment_tolerance_type TEXT, matching_order TEXT, write_date TEXT
);
CREATE TABLE account_reconcile_model_line (
 id INTEGER PRIMARY KEY, model_id INTEGER REFERENCES account_reconcile_model(id) DEFERRABLE INITIALLY DEFERRED, company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 sequence INTEGER, account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED, partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
 label TEXT, amount_type TEXT, amount TEXT, amount_string TEXT, write_date TEXT
);
CREATE TABLE account_reconcile_model_line_account_tax_rel (line_id INTEGER NOT NULL REFERENCES account_reconcile_model_line(id) DEFERRABLE INITIALLY DEFERRED, tax_id INTEGER NOT NULL REFERENCES account_tax(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(line_id,tax_id));
CREATE TABLE account_reconcile_model_journal_rel (model_id INTEGER NOT NULL REFERENCES account_reconcile_model(id) DEFERRABLE INITIALLY DEFERRED, journal_id INTEGER NOT NULL REFERENCES account_journal(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(model_id,journal_id));
CREATE TABLE account_reconcile_model_partner_rel (model_id INTEGER NOT NULL REFERENCES account_reconcile_model(id) DEFERRABLE INITIALLY DEFERRED, partner_id INTEGER NOT NULL REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(model_id,partner_id));
ALTER TABLE account_journal ADD COLUMN bank_account_id INTEGER REFERENCES res_partner_bank(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_journal ADD COLUMN suspense_account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE pos_session ADD COLUMN bank_statement_id INTEGER REFERENCES account_bank_statement(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE pos_session ADD COLUMN opening_balance TEXT;
ALTER TABLE pos_session ADD COLUMN closing_balance TEXT;
ALTER TABLE pos_session ADD COLUMN closing_difference TEXT;
ALTER TABLE pos_session ADD COLUMN total_payments_amount TEXT;
ALTER TABLE account_move ADD COLUMN pos_session_sales_id INTEGER REFERENCES pos_session(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_move ADD COLUMN pos_session_refunds_id INTEGER REFERENCES pos_session(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_move ADD COLUMN pos_session_correction_id INTEGER REFERENCES pos_session(id) DEFERRABLE INITIALLY DEFERRED;
DELETE FROM sync_cursor WHERE model IN ('res.partner.bank','account.bank.statement','account.bank.statement.line','account.reconcile.model','account.reconcile.model.line','account.journal','pos.session','account.move');
PRAGMA user_version = 15;
COMMIT;
