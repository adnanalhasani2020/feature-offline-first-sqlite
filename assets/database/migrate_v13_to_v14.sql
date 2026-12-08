-- V14: Odoo 20 stock valuation and landed costs (server snapshots).
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v14_guard (previous_version INTEGER CHECK(previous_version=13));
INSERT OR ROLLBACK INTO matjari_v14_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v14_guard;
CREATE TABLE product_value (
 id INTEGER PRIMARY KEY, product_id INTEGER REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, lot_id INTEGER REFERENCES stock_lot(id) DEFERRABLE INITIALLY DEFERRED, move_id INTEGER REFERENCES stock_move(id) DEFERRABLE INITIALLY DEFERRED,
 quantity TEXT, old_cost TEXT, new_cost TEXT, old_value TEXT, new_value TEXT, adjustment TEXT,
 value TEXT NOT NULL, company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
 date TEXT NOT NULL, user_id INTEGER, description TEXT, account_move_id INTEGER REFERENCES account_move(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT
);
CREATE INDEX product_value_company_date_idx ON product_value(company_id,date);
CREATE INDEX product_value_product_idx ON product_value(product_id,company_id,date);
CREATE INDEX product_value_move_idx ON product_value(move_id);
CREATE TABLE product_valuation_snapshot (
 product_id INTEGER NOT NULL REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 company_currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, avg_cost TEXT,total_value TEXT,fetched_at TEXT NOT NULL,
 PRIMARY KEY(product_id,company_id)
);
CREATE TABLE stock_lot_valuation_snapshot (
 lot_id INTEGER NOT NULL REFERENCES stock_lot(id) DEFERRABLE INITIALLY DEFERRED, company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 company_currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, avg_cost TEXT,total_value TEXT,standard_price TEXT,
 fetched_at TEXT NOT NULL, PRIMARY KEY(lot_id,company_id)
);
ALTER TABLE product_template ADD COLUMN lot_valuated INTEGER CHECK(lot_valuated IN(0,1));
ALTER TABLE stock_move ADD COLUMN company_currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_move ADD COLUMN value TEXT;
ALTER TABLE stock_move ADD COLUMN value_justification TEXT;
ALTER TABLE stock_move ADD COLUMN value_computed_justification TEXT;
ALTER TABLE stock_move ADD COLUMN standard_price TEXT;
ALTER TABLE stock_move ADD COLUMN remaining_qty TEXT;
ALTER TABLE stock_move ADD COLUMN remaining_value TEXT;
ALTER TABLE stock_move ADD COLUMN is_in INTEGER CHECK(is_in IN(0,1));
ALTER TABLE stock_move ADD COLUMN is_out INTEGER CHECK(is_out IN(0,1));
ALTER TABLE stock_move ADD COLUMN is_dropship INTEGER CHECK(is_dropship IN(0,1));
ALTER TABLE stock_move ADD COLUMN is_valued INTEGER CHECK(is_valued IN(0,1));
ALTER TABLE stock_move ADD COLUMN to_refund INTEGER CHECK(to_refund IN(0,1));
ALTER TABLE stock_move ADD COLUMN account_move_id INTEGER REFERENCES account_move(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_move ADD COLUMN valuation_fetched_at TEXT;
ALTER TABLE stock_quant ADD COLUMN value TEXT;
ALTER TABLE stock_quant ADD COLUMN currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_quant ADD COLUMN accounting_date TEXT;
ALTER TABLE stock_quant ADD COLUMN cost_method TEXT;
ALTER TABLE stock_quant ADD COLUMN valuation_fetched_at TEXT;
ALTER TABLE account_move ADD COLUMN closing_datetime TEXT;
ALTER TABLE account_move_line ADD COLUMN stock_move_id INTEGER REFERENCES stock_move(id) DEFERRABLE INITIALLY DEFERRED;
CREATE TABLE stock_move_cogs_line_rel (
 move_id INTEGER NOT NULL REFERENCES stock_move(id) DEFERRABLE INITIALLY DEFERRED, line_id INTEGER NOT NULL REFERENCES account_move_line(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(move_id,line_id)
);
CREATE TABLE stock_landed_cost (
 id INTEGER PRIMARY KEY, name TEXT, date TEXT, target_model TEXT, description TEXT, amount_total TEXT,
 state TEXT, account_move_id INTEGER REFERENCES account_move(id) DEFERRABLE INITIALLY DEFERRED, account_journal_id INTEGER REFERENCES account_journal(id) DEFERRABLE INITIALLY DEFERRED,
 company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, vendor_bill_id INTEGER REFERENCES account_move(id) DEFERRABLE INITIALLY DEFERRED, currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT
);
CREATE TABLE stock_landed_cost_lines (
 id INTEGER PRIMARY KEY, cost_id INTEGER NOT NULL REFERENCES stock_landed_cost(id) DEFERRABLE INITIALLY DEFERRED, product_id INTEGER NOT NULL REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED,
 name TEXT, price_unit TEXT NOT NULL, split_method TEXT, account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT
);
CREATE TABLE stock_valuation_adjustment_lines (
 id INTEGER PRIMARY KEY, cost_id INTEGER NOT NULL REFERENCES stock_landed_cost(id) DEFERRABLE INITIALLY DEFERRED, cost_line_id INTEGER REFERENCES stock_landed_cost_lines(id) DEFERRABLE INITIALLY DEFERRED,
 move_id INTEGER REFERENCES stock_move(id) DEFERRABLE INITIALLY DEFERRED, product_id INTEGER NOT NULL REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED,
 name TEXT, quantity TEXT, weight TEXT, volume TEXT, former_cost TEXT, additional_landed_cost TEXT, final_cost TEXT,
 write_date TEXT
);
CREATE TABLE stock_landed_cost_picking_rel (
 cost_id INTEGER NOT NULL REFERENCES stock_landed_cost(id) DEFERRABLE INITIALLY DEFERRED, picking_id INTEGER NOT NULL REFERENCES stock_picking(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(cost_id,picking_id)
);
CREATE TABLE stock_landed_cost_line_product_rel (
 cost_line_id INTEGER NOT NULL REFERENCES stock_landed_cost_lines(id) DEFERRABLE INITIALLY DEFERRED, product_id INTEGER NOT NULL REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(cost_line_id,product_id)
);
DELETE FROM sync_cursor WHERE model IN ('product.template','product.product','stock.lot','stock.move','stock.quant','account.move','account.move.line','product.value','stock.landed.cost','stock.landed.cost.lines','stock.valuation.adjustment.lines');
PRAGMA user_version = 14;
COMMIT;
