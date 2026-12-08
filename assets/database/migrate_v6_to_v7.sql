-- Caller rolls back on error. Apply in a single connection.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v7_guard (previous_version INTEGER CHECK(previous_version=6), missing_quant_reference INTEGER CHECK(missing_quant_reference=0));
INSERT OR ROLLBACK INTO matjari_v7_guard SELECT user_version, EXISTS (
    SELECT 1 FROM stock_quant q
    LEFT JOIN stock_package p ON p.id=q.package_id
    LEFT JOIN res_partner o ON o.id=q.owner_id
    WHERE (q.package_id IS NOT NULL AND p.id IS NULL) OR (q.owner_id IS NOT NULL AND o.id IS NULL)
) FROM pragma_user_version;
DROP TABLE matjari_v7_guard;

CREATE TABLE res_country (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    code TEXT NOT NULL,
    phone_code INTEGER,
    currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
    write_date TEXT
);

CREATE TABLE res_country_state (
    id INTEGER PRIMARY KEY,
    country_id INTEGER NOT NULL REFERENCES res_country(id) DEFERRABLE INITIALLY DEFERRED,
    name TEXT NOT NULL,
    code TEXT NOT NULL,
    write_date TEXT
);

CREATE TABLE res_country_group (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    code TEXT,
    write_date TEXT
);

CREATE TABLE res_currency_rate (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    rate TEXT CHECK (CAST(rate AS REAL)>0),
    company_rate TEXT,
    inverse_company_rate TEXT,
    currency_id INTEGER NOT NULL REFERENCES res_currency(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    write_date TEXT
);

CREATE TABLE product_attribute (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    sequence INTEGER,
    active INTEGER CHECK (active IN (0, 1)),
    create_variant TEXT NOT NULL,
    display_type TEXT NOT NULL,
    write_date TEXT
);

CREATE TABLE product_attribute_value (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    attribute_id INTEGER NOT NULL REFERENCES product_attribute(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    sequence INTEGER,
    active INTEGER CHECK (active IN (0, 1)),
    html_color TEXT,
    is_custom INTEGER CHECK (is_custom IN (0, 1)),
    default_extra_price TEXT,
    write_date TEXT
);

CREATE TABLE product_template_attribute_line (
    id INTEGER PRIMARY KEY,
    product_tmpl_id INTEGER NOT NULL REFERENCES product_template(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    attribute_id INTEGER NOT NULL REFERENCES product_attribute(id) DEFERRABLE INITIALLY DEFERRED,
    sequence INTEGER,
    active INTEGER CHECK (active IN (0, 1)),
    write_date TEXT
);

CREATE TABLE product_template_attribute_value (
    id INTEGER PRIMARY KEY,
    attribute_line_id INTEGER NOT NULL REFERENCES product_template_attribute_line(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    product_attribute_value_id INTEGER NOT NULL REFERENCES product_attribute_value(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    sequence INTEGER,
    ptav_active INTEGER CHECK (ptav_active IN (0, 1)),
    price_extra TEXT,
    write_date TEXT
);

CREATE TABLE account_fiscal_position (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    sequence INTEGER,
    active INTEGER CHECK (active IN (0, 1)),
    company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    auto_apply INTEGER CHECK (auto_apply IN (0, 1)),
    vat_required INTEGER CHECK (vat_required IN (0, 1)),
    country_id INTEGER REFERENCES res_country(id) DEFERRABLE INITIALLY DEFERRED,
    country_group_id INTEGER REFERENCES res_country_group(id) DEFERRABLE INITIALLY DEFERRED,
    zip_from TEXT,
    zip_to TEXT,
    foreign_vat TEXT,
    write_date TEXT
);

CREATE TABLE account_fiscal_position_account (
    id INTEGER PRIMARY KEY,
    position_id INTEGER NOT NULL REFERENCES account_fiscal_position(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    account_src_id INTEGER NOT NULL REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED,
    account_dest_id INTEGER NOT NULL REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED,
    write_date TEXT
);

CREATE TABLE account_tax_repartition_line (
    id INTEGER PRIMARY KEY,
    tax_id INTEGER REFERENCES account_tax(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED,
    factor_percent TEXT NOT NULL,
    repartition_type TEXT NOT NULL,
    document_type TEXT NOT NULL,
    sequence INTEGER,
    use_in_tax_closing INTEGER CHECK (use_in_tax_closing IN (0, 1)),
    write_date TEXT
);

CREATE TABLE account_account_tag (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    country_id INTEGER REFERENCES res_country(id) DEFERRABLE INITIALLY DEFERRED,
    applicability TEXT NOT NULL,
    active INTEGER CHECK (active IN (0, 1)),
    write_date TEXT
);

CREATE TABLE stock_scrap_reason_tag (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    sequence INTEGER,
    color INTEGER,
    write_date TEXT
);

ALTER TABLE res_partner ADD COLUMN commercial_partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE res_partner ADD COLUMN country_id INTEGER REFERENCES res_country(id) DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE res_partner ADD COLUMN state_id INTEGER REFERENCES res_country_state(id) DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE res_partner ADD COLUMN street2 TEXT;

ALTER TABLE res_partner ADD COLUMN zip TEXT;

ALTER TABLE res_partner ADD COLUMN customer_rank INTEGER;

ALTER TABLE res_partner ADD COLUMN supplier_rank INTEGER;

ALTER TABLE res_partner ADD COLUMN property_account_position_id INTEGER REFERENCES account_fiscal_position(id) DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE res_partner ADD COLUMN property_payment_term_id INTEGER REFERENCES account_payment_term(id) DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE res_partner ADD COLUMN property_supplier_payment_term_id INTEGER REFERENCES account_payment_term(id) DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE account_move ADD COLUMN fiscal_position_id INTEGER REFERENCES account_fiscal_position(id) DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE account_move ADD COLUMN commercial_partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE account_move_line ADD COLUMN tax_repartition_line_id INTEGER REFERENCES account_tax_repartition_line(id) DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE sale_order ADD COLUMN fiscal_position_id INTEGER REFERENCES account_fiscal_position(id) DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE purchase_order ADD COLUMN fiscal_position_id INTEGER REFERENCES account_fiscal_position(id) DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE account_tax ADD COLUMN country_id INTEGER REFERENCES res_country(id) DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE account_tax_group ADD COLUMN country_id INTEGER REFERENCES res_country(id) DEFERRABLE INITIALLY DEFERRED;

CREATE TABLE product_variant_combination (
    product_product_id INTEGER NOT NULL REFERENCES product_product(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    product_template_attribute_value_id INTEGER NOT NULL REFERENCES product_template_attribute_value(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (product_product_id, product_template_attribute_value_id)
);

CREATE TABLE product_attribute_value_product_template_attribute_line_rel (
    product_attribute_value_id INTEGER NOT NULL REFERENCES product_attribute_value(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    product_template_attribute_line_id INTEGER NOT NULL REFERENCES product_template_attribute_line(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (product_attribute_value_id, product_template_attribute_line_id)
);

CREATE TABLE product_template_attribute_excluded_value_ids_rel (
    product_template_attribute_value_id INTEGER NOT NULL REFERENCES product_template_attribute_value(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    excluded_product_template_attribute_value_id INTEGER NOT NULL REFERENCES product_template_attribute_value(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (product_template_attribute_value_id, excluded_product_template_attribute_value_id)
);

CREATE TABLE res_country_res_country_group_rel (
    res_country_id INTEGER NOT NULL REFERENCES res_country(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    res_country_group_id INTEGER NOT NULL REFERENCES res_country_group(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (res_country_id, res_country_group_id)
);

CREATE TABLE account_fiscal_position_res_country_state_rel (
    account_fiscal_position_id INTEGER NOT NULL REFERENCES account_fiscal_position(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    res_country_state_id INTEGER NOT NULL REFERENCES res_country_state(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (account_fiscal_position_id, res_country_state_id)
);

CREATE TABLE account_fiscal_position_account_tax_rel (
    account_tax_id INTEGER NOT NULL REFERENCES account_tax(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    account_fiscal_position_id INTEGER NOT NULL REFERENCES account_fiscal_position(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (account_tax_id, account_fiscal_position_id)
);

CREATE TABLE account_tax_alternatives (
    dest_tax_id INTEGER NOT NULL REFERENCES account_tax(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    src_tax_id INTEGER NOT NULL REFERENCES account_tax(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (dest_tax_id, src_tax_id)
);

CREATE TABLE account_account_tag_account_tax_repartition_line_rel (
    account_account_tag_id INTEGER NOT NULL REFERENCES account_account_tag(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    account_tax_repartition_line_id INTEGER NOT NULL REFERENCES account_tax_repartition_line(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (account_account_tag_id, account_tax_repartition_line_id)
);

CREATE TABLE account_account_tag_account_move_line_rel (
    account_account_tag_id INTEGER NOT NULL REFERENCES account_account_tag(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    account_move_line_id INTEGER NOT NULL REFERENCES account_move_line(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (account_account_tag_id, account_move_line_id)
);

CREATE TABLE stock_move_stock_scrap_reason_tag_rel (
    stock_move_id INTEGER NOT NULL REFERENCES stock_move(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    stock_scrap_reason_tag_id INTEGER NOT NULL REFERENCES stock_scrap_reason_tag(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (stock_move_id, stock_scrap_reason_tag_id)
);

CREATE TABLE stock_quant_v7 (id INTEGER PRIMARY KEY,
    product_id INTEGER NOT NULL REFERENCES product_product(id),
    location_id INTEGER NOT NULL REFERENCES stock_location(id),
    company_id INTEGER REFERENCES res_company(id),
    lot_id INTEGER REFERENCES stock_lot(id),
    package_id INTEGER REFERENCES stock_package(id) DEFERRABLE INITIALLY DEFERRED,
    owner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
    quantity TEXT NOT NULL,
    reserved_quantity TEXT NOT NULL,
    in_date TEXT,
    write_date TEXT,
    fetched_at TEXT NOT NULL,
    inventory_quantity TEXT,
    inventory_quantity_set INTEGER CHECK (inventory_quantity_set IN (0,
    1)),
    inventory_diff_quantity TEXT,
    inventory_date TEXT,
    last_count_date TEXT,
    is_outdated INTEGER CHECK (is_outdated IN (0,
    1)),
    user_id INTEGER);

INSERT INTO stock_quant_v7 (id, product_id, location_id, company_id, lot_id, package_id, owner_id, quantity, reserved_quantity, in_date, write_date, fetched_at, inventory_quantity, inventory_quantity_set, inventory_diff_quantity, inventory_date, last_count_date, is_outdated, user_id)
SELECT id, product_id, location_id, company_id, lot_id, package_id, owner_id, quantity, reserved_quantity, in_date, write_date, fetched_at, inventory_quantity, inventory_quantity_set, inventory_diff_quantity, inventory_date, last_count_date, is_outdated, user_id FROM stock_quant;

DROP TABLE stock_quant;

ALTER TABLE stock_quant_v7 RENAME TO stock_quant;

CREATE INDEX quant_product_location_idx ON stock_quant(product_id,location_id);

CREATE INDEX stock_quant_inventory_schedule_idx ON stock_quant(user_id, inventory_date);

CREATE UNIQUE INDEX currency_rate_company_day ON res_currency_rate(currency_id,company_id,name) WHERE company_id IS NOT NULL;

CREATE UNIQUE INDEX currency_rate_shared_day ON res_currency_rate(currency_id,name) WHERE company_id IS NULL;

CREATE INDEX tax_repartition_document_idx ON account_tax_repartition_line(tax_id,document_type,sequence);

DELETE FROM sync_cursor WHERE model IN ('res.partner', 'account.move', 'account.move.line', 'sale.order', 'purchase.order', 'account.tax', 'account.tax.group', 'product.product', 'stock.move');

PRAGMA user_version = 7;
COMMIT;
