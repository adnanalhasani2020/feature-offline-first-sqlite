-- V34: merchant credit, payment terms, invoice and payment snapshots.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v34_guard(previous_version INTEGER CHECK(previous_version=33));
INSERT OR ROLLBACK INTO matjari_v34_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v34_guard;
ALTER TABLE res_partner_company_settings ADD COLUMN property_payment_term_id INTEGER REFERENCES account_payment_term(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE res_partner_company_settings ADD COLUMN property_supplier_payment_term_id INTEGER REFERENCES account_payment_term(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE res_partner_company_settings ADD COLUMN ignore_abnormal_invoice_date INTEGER CHECK(ignore_abnormal_invoice_date IN(0,1));
ALTER TABLE res_partner_company_settings ADD COLUMN ignore_abnormal_invoice_amount INTEGER CHECK(ignore_abnormal_invoice_amount IN(0,1));
ALTER TABLE partner_receivable_payable_snapshot ADD COLUMN show_credit_limit INTEGER CHECK(show_credit_limit IN(0,1));
ALTER TABLE partner_receivable_payable_snapshot ADD COLUMN total_invoiced TEXT;
ALTER TABLE partner_receivable_payable_snapshot ADD COLUMN supplier_invoice_count INTEGER;
ALTER TABLE partner_receivable_payable_snapshot ADD COLUMN account_move_count INTEGER;
ALTER TABLE account_payment_term ADD COLUMN display_on_invoice INTEGER CHECK(display_on_invoice IN(0,1));
ALTER TABLE account_payment_term ADD COLUMN currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_move ADD COLUMN partner_bank_id INTEGER REFERENCES res_partner_bank(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_move ADD COLUMN bank_partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_move ADD COLUMN expected_currency_rate TEXT;
ALTER TABLE account_move ADD COLUMN amount_untaxed_in_currency_signed TEXT;
ALTER TABLE account_move ADD COLUMN amount_total_in_currency_signed TEXT;
ALTER TABLE account_move ADD COLUMN status_in_payment TEXT;
ALTER TABLE account_move ADD COLUMN invoice_has_outstanding INTEGER CHECK(invoice_has_outstanding IN(0,1));
ALTER TABLE account_move ADD COLUMN has_reconciled_entries INTEGER CHECK(has_reconciled_entries IN(0,1));
ALTER TABLE account_move ADD COLUMN reversal_move_count INTEGER;
ALTER TABLE account_move ADD COLUMN payment_count INTEGER;
ALTER TABLE account_move ADD COLUMN partner_credit_warning TEXT;
ALTER TABLE account_move ADD COLUMN payment_term_details TEXT;
ALTER TABLE account_move ADD COLUMN show_payment_term_details INTEGER CHECK(show_payment_term_details IN(0,1));
ALTER TABLE account_move ADD COLUMN show_discount_details INTEGER CHECK(show_discount_details IN(0,1));
ALTER TABLE account_payment ADD COLUMN partner_bank_id INTEGER REFERENCES res_partner_bank(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_payment ADD COLUMN return_partner_bank_id INTEGER REFERENCES res_partner_bank(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_payment ADD COLUMN payment_method_code TEXT;
ALTER TABLE account_payment ADD COLUMN payment_receipt_title TEXT;
ALTER TABLE account_payment ADD COLUMN reconciled_invoices_count INTEGER;
ALTER TABLE account_payment ADD COLUMN reconciled_bills_count INTEGER;
ALTER TABLE account_payment ADD COLUMN reconciled_statement_lines_count INTEGER;
ALTER TABLE account_payment ADD COLUMN show_partner_bank_account INTEGER CHECK(show_partner_bank_account IN(0,1));
ALTER TABLE account_payment ADD COLUMN require_partner_bank_account INTEGER CHECK(require_partner_bank_account IN(0,1));
-- Read-only local projection of account.payment.duplicate_payment_ids.
CREATE TABLE account_payment_duplicate_rel (
 payment_id INTEGER NOT NULL REFERENCES account_payment(id) DEFERRABLE INITIALLY DEFERRED,
 duplicate_id INTEGER NOT NULL REFERENCES account_payment(id) DEFERRABLE INITIALLY DEFERRED,
 PRIMARY KEY(payment_id,duplicate_id)
);
CREATE INDEX merchant_payment_company_partner_date_idx ON account_payment(company_id,partner_id,date);
CREATE INDEX merchant_invoice_due_idx ON account_move(company_id,payment_state,invoice_date_due);
CREATE INDEX merchant_partner_terms_idx ON res_partner_company_settings(company_id,property_payment_term_id);
DELETE FROM sync_cursor WHERE model IN ('res.partner','account.payment.term','account.move','account.payment');
PRAGMA user_version = 34;
COMMIT;
