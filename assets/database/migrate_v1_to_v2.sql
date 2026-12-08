-- Read-only Odoo document snapshots, one cache_scope per file as in v1.
-- Source revision and import contract: docs/sqlite-v2.md.
-- Apply once to v1. The caller must roll back on any error.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;

-- A direct invocation against an empty or differently versioned file must fail.
CREATE TEMP TABLE matjari_v2_precondition (version INTEGER NOT NULL CHECK (version = 1));
INSERT OR ROLLBACK INTO matjari_v2_precondition SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v2_precondition;

-- product.uom._barcode_uniq in the product module.
DROP INDEX product_uom_barcode_idx;
CREATE UNIQUE INDEX product_uom_barcode_idx ON product_uom(barcode);

CREATE TABLE account_account (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    code TEXT,
    account_type TEXT NOT NULL,
    reconcile INTEGER CHECK (reconcile IN (0, 1)),
    active INTEGER CHECK (active IN (0, 1)),
    currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
    write_date TEXT
);

CREATE TABLE account_journal (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    code TEXT NOT NULL,
    type TEXT NOT NULL,
    company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
    active INTEGER CHECK (active IN (0, 1)),
    write_date TEXT
);

CREATE TABLE account_payment_term (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    sequence INTEGER NOT NULL,
    active INTEGER CHECK (active IN (0, 1)),
    early_discount INTEGER CHECK (early_discount IN (0, 1)),
    discount_percentage TEXT,
    discount_days INTEGER,
    early_pay_discount_computation TEXT,
    write_date TEXT
);

CREATE TABLE account_payment_term_line (
    id INTEGER PRIMARY KEY,
    payment_id INTEGER NOT NULL REFERENCES account_payment_term(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    value TEXT NOT NULL,
    value_amount TEXT,
    delay_type TEXT NOT NULL,
    days_next_month TEXT,
    nb_days INTEGER,
    write_date TEXT
);

CREATE TABLE account_tax_group (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    sequence INTEGER,
    company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    write_date TEXT
);

CREATE TABLE account_tax (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    tax_group_id INTEGER NOT NULL REFERENCES account_tax_group(id) DEFERRABLE INITIALLY DEFERRED,
    type_tax_use TEXT NOT NULL,
    amount_type TEXT NOT NULL,
    amount TEXT NOT NULL,
    sequence INTEGER NOT NULL,
    price_include INTEGER CHECK (price_include IN (0, 1)),
    price_include_override TEXT,
    include_base_amount INTEGER CHECK (include_base_amount IN (0, 1)),
    is_base_affected INTEGER CHECK (is_base_affected IN (0, 1)),
    active INTEGER CHECK (active IN (0, 1)),
    invoice_label TEXT,
    write_date TEXT
);

CREATE TABLE sale_order (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    partner_id INTEGER NOT NULL REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
    partner_invoice_id INTEGER NOT NULL REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
    partner_shipping_id INTEGER NOT NULL REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
    currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
    currency_rate TEXT,
    pricelist_id INTEGER REFERENCES product_pricelist(id) DEFERRABLE INITIALLY DEFERRED,
    payment_term_id INTEGER REFERENCES account_payment_term(id) DEFERRABLE INITIALLY DEFERRED,
    date_order TEXT NOT NULL,
    validity_date TEXT,
    state TEXT,
    invoice_status TEXT,
    client_order_ref TEXT,
    origin TEXT,
    locked INTEGER CHECK (locked IN (0, 1)),
    amount_untaxed TEXT,
    amount_tax TEXT,
    amount_total TEXT,
    write_date TEXT
);

CREATE TABLE purchase_order (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    partner_id INTEGER NOT NULL REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
    currency_id INTEGER NOT NULL REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
    currency_rate TEXT,
    payment_term_id INTEGER REFERENCES account_payment_term(id) DEFERRABLE INITIALLY DEFERRED,
    partner_ref TEXT,
    origin TEXT,
    date_order TEXT NOT NULL,
    date_approve TEXT,
    date_planned TEXT,
    state TEXT,
    invoice_status TEXT,
    locked INTEGER CHECK (locked IN (0, 1)),
    amount_untaxed TEXT,
    amount_tax TEXT,
    amount_total TEXT,
    write_date TEXT
);

CREATE TABLE sale_order_line (
    id INTEGER PRIMARY KEY,
    order_id INTEGER NOT NULL REFERENCES sale_order(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    sequence INTEGER,
    display_type TEXT,
    parent_id INTEGER REFERENCES sale_order_line(id) DEFERRABLE INITIALLY DEFERRED,
    name TEXT,
    product_id INTEGER REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED,
    product_uom_id INTEGER REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED,
    product_uom_qty TEXT NOT NULL,
    qty_delivered TEXT,
    qty_invoiced TEXT,
    qty_to_invoice TEXT,
    price_unit TEXT NOT NULL,
    discount TEXT,
    price_subtotal TEXT,
    price_tax TEXT,
    price_total TEXT,
    is_downpayment INTEGER CHECK (is_downpayment IN (0, 1)),
    section_qty TEXT,
    section_uom_id INTEGER REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED,
    write_date TEXT,
    CHECK (display_type IS NOT NULL OR is_downpayment = 1 OR product_uom_id IS NOT NULL),
    CHECK (display_type IS NULL OR (product_id IS NULL AND product_uom_id IS NULL))
);

CREATE TABLE purchase_order_line (
    id INTEGER PRIMARY KEY,
    order_id INTEGER NOT NULL REFERENCES purchase_order(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    sequence INTEGER,
    display_type TEXT,
    parent_id INTEGER REFERENCES purchase_order_line(id) DEFERRABLE INITIALLY DEFERRED,
    name TEXT,
    product_id INTEGER REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED,
    uom_id INTEGER REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED,
    product_qty TEXT NOT NULL,
    product_uom_qty TEXT,
    qty_received TEXT,
    qty_invoiced TEXT,
    qty_to_invoice TEXT,
    date_planned TEXT,
    price_unit TEXT NOT NULL,
    discount TEXT,
    price_subtotal TEXT,
    price_tax TEXT,
    price_total TEXT,
    is_downpayment INTEGER CHECK (is_downpayment IN (0, 1)),
    write_date TEXT,
    CHECK (display_type IS NOT NULL OR is_downpayment = 1 OR (product_id IS NOT NULL AND uom_id IS NOT NULL AND date_planned IS NOT NULL)),
    CHECK (display_type IS NULL OR (product_id IS NULL AND uom_id IS NULL AND date_planned IS NULL))
);

CREATE TABLE account_move (
    id INTEGER PRIMARY KEY,
    name TEXT,
    ref TEXT,
    move_type TEXT NOT NULL,
    state TEXT NOT NULL,
    date TEXT NOT NULL,
    company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    journal_id INTEGER NOT NULL REFERENCES account_journal(id) DEFERRABLE INITIALLY DEFERRED,
    partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
    currency_id INTEGER NOT NULL REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
    invoice_currency_rate TEXT,
    invoice_date TEXT,
    invoice_date_due TEXT,
    invoice_origin TEXT,
    invoice_payment_term_id INTEGER REFERENCES account_payment_term(id) DEFERRABLE INITIALLY DEFERRED,
    payment_reference TEXT,
    payment_state TEXT,
    amount_untaxed TEXT,
    amount_tax TEXT,
    amount_total TEXT,
    amount_residual TEXT,
    reversed_entry_id INTEGER REFERENCES account_move(id) DEFERRABLE INITIALLY DEFERRED,
    write_date TEXT
);

CREATE TABLE account_move_line (
    id INTEGER PRIMARY KEY,
    move_id INTEGER NOT NULL REFERENCES account_move(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    sequence INTEGER,
    display_type TEXT NOT NULL,
    parent_id INTEGER REFERENCES account_move_line(id) DEFERRABLE INITIALLY DEFERRED,
    name TEXT,
    partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
    account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED,
    currency_id INTEGER NOT NULL REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
    product_id INTEGER REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED,
    product_uom_id INTEGER REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED,
    quantity TEXT,
    price_unit TEXT,
    discount TEXT,
    price_subtotal TEXT,
    price_total TEXT,
    debit TEXT,
    credit TEXT,
    balance TEXT,
    amount_currency TEXT,
    amount_residual TEXT,
    amount_residual_currency TEXT,
    date_maturity TEXT,
    tax_line_id INTEGER REFERENCES account_tax(id) DEFERRABLE INITIALLY DEFERRED,
    purchase_line_id INTEGER REFERENCES purchase_order_line(id) ON DELETE SET NULL DEFERRABLE INITIALLY DEFERRED,
    write_date TEXT,
    CHECK ((display_type IN ('line_section', 'line_subsection', 'line_note')) = (account_id IS NULL))
);

CREATE TABLE account_account_res_company_rel (
    account_account_id INTEGER NOT NULL REFERENCES account_account(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    res_company_id INTEGER NOT NULL REFERENCES res_company(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (account_account_id, res_company_id)
);

CREATE TABLE account_tax_filiation_rel (
    parent_tax INTEGER NOT NULL REFERENCES account_tax(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    child_tax INTEGER NOT NULL REFERENCES account_tax(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (parent_tax, child_tax)
);

CREATE TABLE account_tax_sale_order_line_rel (
    sale_order_line_id INTEGER NOT NULL REFERENCES sale_order_line(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    account_tax_id INTEGER NOT NULL REFERENCES account_tax(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (sale_order_line_id, account_tax_id)
);

CREATE TABLE account_tax_purchase_order_line_rel (
    purchase_order_line_id INTEGER NOT NULL REFERENCES purchase_order_line(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    account_tax_id INTEGER NOT NULL REFERENCES account_tax(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (purchase_order_line_id, account_tax_id)
);

CREATE TABLE account_move_line_account_tax_rel (
    account_move_line_id INTEGER NOT NULL REFERENCES account_move_line(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    account_tax_id INTEGER NOT NULL REFERENCES account_tax(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (account_move_line_id, account_tax_id)
);

CREATE TABLE sale_order_line_invoice_rel (
    order_line_id INTEGER NOT NULL REFERENCES sale_order_line(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    invoice_line_id INTEGER NOT NULL REFERENCES account_move_line(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (order_line_id, invoice_line_id)
);

CREATE INDEX sale_order_partner_id_idx ON sale_order(partner_id, date_order);
CREATE INDEX purchase_order_partner_id_idx ON purchase_order(partner_id, date_order);
CREATE INDEX account_move_partner_id_idx ON account_move(partner_id, date);
CREATE INDEX sale_order_line_order_id_idx ON sale_order_line(order_id, sequence, id);
CREATE INDEX purchase_order_line_order_id_idx ON purchase_order_line(order_id, sequence, id);
CREATE INDEX account_move_line_move_id_idx ON account_move_line(move_id, sequence, id);
CREATE INDEX account_move_reversed_entry_id_idx ON account_move(reversed_entry_id);
CREATE INDEX account_move_line_purchase_line_id_idx ON account_move_line(purchase_line_id);
CREATE INDEX sale_order_line_invoice_rel_invoice_line_id_idx ON sale_order_line_invoice_rel(invoice_line_id);
CREATE INDEX account_payment_term_line_payment_id_idx ON account_payment_term_line(payment_id);

-- account.move.invoice_line_ids is a filtered subset of line_ids.
CREATE VIEW invoice_line_ids AS
SELECT * FROM account_move_line
WHERE display_type IN ('product', 'line_section', 'line_subsection', 'line_note');

PRAGMA user_version = 2;
COMMIT;
