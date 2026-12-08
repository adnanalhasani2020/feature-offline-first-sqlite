-- V17: commercial document coverage and company-scoped partner properties.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v17_guard (previous_version INTEGER CHECK(previous_version=16));
INSERT OR ROLLBACK INTO matjari_v17_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v17_guard;
CREATE TABLE crm_team (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, sequence INTEGER, active INTEGER CHECK(active IN(0,1)),
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, user_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT
);
ALTER TABLE sale_order ADD COLUMN user_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE sale_order ADD COLUMN team_id INTEGER REFERENCES crm_team(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE sale_order ADD COLUMN note TEXT;
ALTER TABLE sale_order ADD COLUMN require_signature INTEGER CHECK(require_signature IN(0,1));
ALTER TABLE sale_order ADD COLUMN prepayment_percent TEXT;
ALTER TABLE sale_order ADD COLUMN warehouse_id INTEGER REFERENCES stock_warehouse(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE sale_order ADD COLUMN picking_policy TEXT;
ALTER TABLE sale_order ADD COLUMN effective_date TEXT;
ALTER TABLE sale_order ADD COLUMN expected_date TEXT;
ALTER TABLE purchase_order ADD COLUMN user_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE purchase_order ADD COLUMN receipt_reminder_email INTEGER CHECK(receipt_reminder_email IN(0,1));
ALTER TABLE purchase_order ADD COLUMN reminder_date_before_receipt INTEGER;
ALTER TABLE purchase_order ADD COLUMN picking_type_id INTEGER REFERENCES stock_picking_type(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE purchase_order ADD COLUMN effective_date TEXT;
ALTER TABLE purchase_order ADD COLUMN date_promised TEXT;
ALTER TABLE stock_warehouse ADD COLUMN partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_warehouse ADD COLUMN pick_type_id INTEGER REFERENCES stock_picking_type(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_warehouse ADD COLUMN pack_type_id INTEGER REFERENCES stock_picking_type(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_warehouse ADD COLUMN out_type_id INTEGER REFERENCES stock_picking_type(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_warehouse ADD COLUMN in_type_id INTEGER REFERENCES stock_picking_type(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_warehouse ADD COLUMN int_type_id INTEGER REFERENCES stock_picking_type(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_warehouse ADD COLUMN qc_type_id INTEGER REFERENCES stock_picking_type(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_warehouse ADD COLUMN store_type_id INTEGER REFERENCES stock_picking_type(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_warehouse ADD COLUMN xdock_type_id INTEGER REFERENCES stock_picking_type(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_picking ADD COLUMN note TEXT;
ALTER TABLE stock_picking ADD COLUMN move_type TEXT;
ALTER TABLE stock_picking ADD COLUMN priority TEXT;
ALTER TABLE stock_picking ADD COLUMN date_deadline TEXT;
ALTER TABLE stock_picking ADD COLUMN user_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_move ADD COLUMN priority TEXT;
ALTER TABLE stock_move ADD COLUMN date_deadline TEXT;
ALTER TABLE stock_move ADD COLUMN procure_method TEXT;
ALTER TABLE stock_move ADD COLUMN rule_id INTEGER REFERENCES stock_rule(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_move ADD COLUMN warehouse_id INTEGER REFERENCES stock_warehouse(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_move ADD COLUMN reference TEXT;
ALTER TABLE stock_warehouse_orderpoint ADD COLUMN snoozed_until TEXT;
ALTER TABLE account_move ADD COLUMN partner_shipping_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_move ADD COLUMN narration TEXT;
ALTER TABLE account_move ADD COLUMN invoice_user_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE res_partner_company_settings ADD COLUMN property_account_position_id INTEGER REFERENCES account_fiscal_position(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE res_partner_company_settings ADD COLUMN property_payment_term_id INTEGER REFERENCES account_payment_term(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE res_partner_company_settings ADD COLUMN property_supplier_payment_term_id INTEGER REFERENCES account_payment_term(id) DEFERRABLE INITIALLY DEFERRED;
-- Existing partner-level properties are retained but not copied across companies:
-- their historical company context is not known. Fetch the scoped properties afresh.
CREATE INDEX sale_order_warehouse_idx ON sale_order(company_id,warehouse_id);
CREATE INDEX stock_move_rule_idx ON stock_move(rule_id);
DELETE FROM sync_cursor WHERE model IN ('crm.team','sale.order','purchase.order','stock.warehouse','stock.picking','stock.move','stock.warehouse.orderpoint','account.move','res.partner');
PRAGMA user_version = 17;
COMMIT;
