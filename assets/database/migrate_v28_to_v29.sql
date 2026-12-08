-- V29: retail receivables, installments and company-context accounting.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v29_guard (previous_version INTEGER CHECK(previous_version=28));
INSERT OR ROLLBACK INTO matjari_v29_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v29_guard;
-- Source fields credit/debit use the root company's hierarchy, not necessarily one branch.
CREATE TABLE partner_receivable_payable_snapshot (
 partner_id INTEGER NOT NULL REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, context_company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, root_company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, credit TEXT, debit TEXT, credit_to_invoice TEXT, days_sales_outstanding TEXT,
 fetched_at TEXT NOT NULL, PRIMARY KEY(partner_id,context_company_id)
);
-- Source account codes and balances depend on company context.
CREATE TABLE account_company_snapshot (
 account_id INTEGER NOT NULL REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED, context_company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, root_company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 company_currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, code TEXT, opening_debit TEXT, opening_credit TEXT, opening_balance TEXT,
 current_balance TEXT, fetched_at TEXT NOT NULL, PRIMARY KEY(account_id,context_company_id)
);
-- Historical residual is evaluated by the server with recon_limit.
CREATE TABLE account_line_residual_date_snapshot (
 line_id INTEGER NOT NULL REFERENCES account_move_line(id) DEFERRABLE INITIALLY DEFERRED, as_of_date TEXT NOT NULL, company_currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
 residual_at_date TEXT, residual_currency_at_date TEXT, fetched_at TEXT NOT NULL, PRIMARY KEY(line_id,as_of_date)
);
-- Distinguish linked payment from payment actually reconciled with an invoice.
CREATE TABLE account_move_reconciled_payment_rel (
 move_id INTEGER NOT NULL REFERENCES account_move(id) DEFERRABLE INITIALLY DEFERRED, payment_id INTEGER NOT NULL REFERENCES account_payment(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(move_id,payment_id)
);
ALTER TABLE res_company ADD COLUMN account_use_credit_limit INTEGER CHECK(account_use_credit_limit IN(0,1));
ALTER TABLE res_company ADD COLUMN account_credit_limit TEXT;
ALTER TABLE res_company ADD COLUMN account_opening_move_id INTEGER REFERENCES account_move(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE res_company ADD COLUMN account_opening_date TEXT;
ALTER TABLE res_company ADD COLUMN transfer_account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE res_company ADD COLUMN fiscalyear_lock_date TEXT;
ALTER TABLE res_company ADD COLUMN tax_lock_date TEXT;
ALTER TABLE res_company ADD COLUMN sale_lock_date TEXT;
ALTER TABLE res_company ADD COLUMN purchase_lock_date TEXT;
ALTER TABLE res_company ADD COLUMN hard_lock_date TEXT;
ALTER TABLE res_partner_company_settings ADD COLUMN use_partner_credit_limit INTEGER CHECK(use_partner_credit_limit IN(0,1));
ALTER TABLE account_payment_term ADD COLUMN note TEXT;
ALTER TABLE account_move ADD COLUMN company_currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_move ADD COLUMN amount_untaxed_signed TEXT;
ALTER TABLE account_move ADD COLUMN amount_tax_signed TEXT;
ALTER TABLE account_move ADD COLUMN amount_total_signed TEXT;
ALTER TABLE account_move ADD COLUMN amount_residual_signed TEXT;
ALTER TABLE account_move ADD COLUMN next_payment_date TEXT;
ALTER TABLE account_move ADD COLUMN no_followup INTEGER CHECK(no_followup IN(0,1));
ALTER TABLE account_move ADD COLUMN delivery_date TEXT;
ALTER TABLE account_move ADD COLUMN statement_line_id INTEGER REFERENCES account_bank_statement_line(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_move ADD COLUMN preferred_payment_method_line_id INTEGER REFERENCES account_payment_method_line(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_move ADD COLUMN is_storno INTEGER CHECK(is_storno IN(0,1));
ALTER TABLE account_move_line ADD COLUMN discount_date TEXT;
ALTER TABLE account_move_line ADD COLUMN discount_amount_currency TEXT;
ALTER TABLE account_move_line ADD COLUMN discount_balance TEXT;
ALTER TABLE account_move_line ADD COLUMN payment_date TEXT;
ALTER TABLE account_move_line ADD COLUMN no_followup INTEGER CHECK(no_followup IN(0,1));
ALTER TABLE account_move_line ADD COLUMN is_storno INTEGER CHECK(is_storno IN(0,1));
ALTER TABLE account_move_line ADD COLUMN reconcile_model_id INTEGER REFERENCES account_reconcile_model(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_payment ADD COLUMN company_currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_payment ADD COLUMN commercial_partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_payment ADD COLUMN paired_internal_transfer_payment_id INTEGER REFERENCES account_payment(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_payment ADD COLUMN is_sent INTEGER CHECK(is_sent IN(0,1));
CREATE INDEX retail_move_partner_date_idx ON account_move(company_id,partner_id,state,date);
CREATE INDEX retail_line_partner_maturity_idx ON account_move_line(partner_id,account_id,date_maturity);
CREATE INDEX retail_partial_debit_date_idx ON account_partial_reconcile(debit_move_id,max_date);
CREATE INDEX retail_partial_credit_date_idx ON account_partial_reconcile(credit_move_id,max_date);
DELETE FROM sync_cursor WHERE model IN ('res.company','res.partner','account.account','account.payment.term','account.move','account.move.line','account.payment','account.partial.reconcile');
PRAGMA user_version = 29;
COMMIT;
