-- Read-only Odoo document snapshots, one cache_scope per file as in v3.
-- Source revision and import contract: README.md.
-- Apply once to v3. The caller must roll back on any error.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;

-- A direct invocation against an empty or differently versioned file must fail.
CREATE TEMP TABLE matjari_v4_precondition (version INTEGER NOT NULL CHECK (version = 3));
INSERT OR ROLLBACK INTO matjari_v4_precondition SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v4_precondition;

CREATE TABLE account_payment_method (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    code TEXT NOT NULL,
    payment_type TEXT NOT NULL,
    write_date TEXT
);

CREATE TABLE account_payment_method_line (
    id INTEGER PRIMARY KEY,
    name TEXT,
    sequence INTEGER,
    journal_id INTEGER REFERENCES account_journal(id) DEFERRABLE INITIALLY DEFERRED,
    payment_method_id INTEGER NOT NULL REFERENCES account_payment_method(id) DEFERRABLE INITIALLY DEFERRED,
    payment_account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED,
    write_date TEXT
);

CREATE TABLE account_payment (
    id INTEGER PRIMARY KEY,
    name TEXT,
    date TEXT NOT NULL,
    company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    journal_id INTEGER NOT NULL REFERENCES account_journal(id) DEFERRABLE INITIALLY DEFERRED,
    move_id INTEGER REFERENCES account_move(id) DEFERRABLE INITIALLY DEFERRED,
    state TEXT NOT NULL,
    partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
    partner_type TEXT NOT NULL,
    payment_type TEXT NOT NULL,
    payment_method_line_id INTEGER REFERENCES account_payment_method_line(id) DEFERRABLE INITIALLY DEFERRED,
    payment_method_id INTEGER REFERENCES account_payment_method(id) DEFERRABLE INITIALLY DEFERRED,
    currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
    amount TEXT,
    amount_signed TEXT,
    amount_company_currency_signed TEXT,
    outstanding_account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED,
    destination_account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED,
    memo TEXT,
    payment_reference TEXT,
    is_reconciled INTEGER CHECK (is_reconciled IN (0, 1)),
    is_matched INTEGER CHECK (is_matched IN (0, 1)),
    write_date TEXT
);

CREATE TABLE account_full_reconcile (
    id INTEGER PRIMARY KEY,
    write_date TEXT
);

CREATE TABLE account_partial_reconcile (
    id INTEGER PRIMARY KEY,
    debit_move_id INTEGER NOT NULL REFERENCES account_move_line(id) DEFERRABLE INITIALLY DEFERRED,
    credit_move_id INTEGER NOT NULL REFERENCES account_move_line(id) DEFERRABLE INITIALLY DEFERRED,
    full_reconcile_id INTEGER REFERENCES account_full_reconcile(id) DEFERRABLE INITIALLY DEFERRED,
    exchange_move_id INTEGER REFERENCES account_move(id) DEFERRABLE INITIALLY DEFERRED,
    company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    company_currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
    debit_currency_id INTEGER NOT NULL REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
    credit_currency_id INTEGER NOT NULL REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
    amount TEXT,
    debit_amount_currency TEXT,
    credit_amount_currency TEXT,
    max_date TEXT,
    write_date TEXT
);

CREATE TABLE account_move__account_payment (
    invoice_id INTEGER NOT NULL REFERENCES account_move(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    payment_id INTEGER NOT NULL REFERENCES account_payment(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (invoice_id, payment_id)
);

ALTER TABLE account_move ADD COLUMN origin_payment_id INTEGER REFERENCES account_payment(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_move_line ADD COLUMN full_reconcile_id INTEGER REFERENCES account_full_reconcile(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_move_line ADD COLUMN reconciled INTEGER CHECK (reconciled IN (0, 1));

CREATE INDEX account_move__account_payment_payment_id_idx ON account_move__account_payment(payment_id);

CREATE INDEX account_move_origin_payment_id_idx ON account_move(origin_payment_id);

CREATE INDEX account_move_line_full_reconcile_id_idx ON account_move_line(full_reconcile_id);

CREATE INDEX account_payment_partner_id_idx ON account_payment(partner_id);

CREATE INDEX account_payment_move_id_idx ON account_payment(move_id);

CREATE INDEX account_partial_reconcile_debit_move_id_idx ON account_partial_reconcile(debit_move_id);

CREATE INDEX account_partial_reconcile_credit_move_id_idx ON account_partial_reconcile(credit_move_id);

CREATE INDEX account_partial_reconcile_full_reconcile_id_idx ON account_partial_reconcile(full_reconcile_id);

-- Older snapshots lack the payment fields even when Odoo write_date is unchanged.
DELETE FROM sync_cursor WHERE model IN ('account.move', 'account.move.line');

PRAGMA user_version = 4;
COMMIT;
