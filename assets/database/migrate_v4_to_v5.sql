-- Apply once to v4; roll back the transaction on error.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v5_precondition (version INTEGER NOT NULL CHECK (version = 4));
INSERT OR ROLLBACK INTO matjari_v5_precondition SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v5_precondition;

-- The optional variant belongs to the same template as the supplier offer.
CREATE UNIQUE INDEX product_product_id_template_idx ON product_product(id, product_tmpl_id);
CREATE TABLE product_supplierinfo (
    id INTEGER PRIMARY KEY,
    partner_id INTEGER NOT NULL REFERENCES res_partner(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    product_tmpl_id INTEGER NOT NULL REFERENCES product_template(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    product_id INTEGER,
    company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    uom_id INTEGER NOT NULL REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED,
    currency_id INTEGER NOT NULL REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
    sequence INTEGER,
    product_name TEXT,
    product_code TEXT,
    min_qty TEXT NOT NULL,
    price TEXT,
    discount TEXT,
    price_discounted TEXT,
    delay INTEGER NOT NULL,
    date_start TEXT,
    date_end TEXT,
    write_date TEXT,
    FOREIGN KEY (product_id, product_tmpl_id) REFERENCES product_product(id, product_tmpl_id) DEFERRABLE INITIALLY DEFERRED,
    CHECK (date_end IS NULL OR date_start IS NULL OR date_end >= date_start)
);
CREATE INDEX supplierinfo_template_vendor_idx ON product_supplierinfo(product_tmpl_id, partner_id, sequence);

CREATE TABLE product_taxes_rel (
    prod_id INTEGER NOT NULL REFERENCES product_template(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    tax_id INTEGER NOT NULL REFERENCES account_tax(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (prod_id, tax_id)
);
CREATE TABLE product_supplier_taxes_rel (
    prod_id INTEGER NOT NULL REFERENCES product_template(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    tax_id INTEGER NOT NULL REFERENCES account_tax(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (prod_id, tax_id)
);

-- Existing templates need their two new tax lists even if write_date hasn't changed.
DELETE FROM sync_cursor WHERE model = 'product.template';
PRAGMA user_version = 5;
COMMIT;
