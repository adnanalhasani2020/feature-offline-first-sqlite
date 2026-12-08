-- Apply on v7 only; caller must rollback on any error.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v8_guard (previous_version INTEGER CHECK(previous_version=7));
INSERT OR ROLLBACK INTO matjari_v8_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v8_guard;

ALTER TABLE product_template ADD COLUMN description TEXT;
ALTER TABLE product_template ADD COLUMN description_sale TEXT;
ALTER TABLE product_template ADD COLUMN description_purchase TEXT;
ALTER TABLE product_template ADD COLUMN is_favorite INTEGER CHECK (is_favorite IN (0,1));
ALTER TABLE product_template ADD COLUMN sequence INTEGER;
ALTER TABLE product_product ADD COLUMN weight TEXT;
ALTER TABLE product_product ADD COLUMN volume TEXT;
ALTER TABLE sale_order ADD COLUMN commitment_date TEXT;
ALTER TABLE sale_order ADD COLUMN signed_by TEXT;
ALTER TABLE sale_order ADD COLUMN signed_on TEXT;
ALTER TABLE purchase_order ADD COLUMN priority TEXT;
ALTER TABLE purchase_order ADD COLUMN note TEXT;
ALTER TABLE purchase_order ADD COLUMN dest_address_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_journal ADD COLUMN default_account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_journal ADD COLUMN profit_account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_journal ADD COLUMN loss_account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_journal ADD COLUMN sequence INTEGER;
ALTER TABLE account_tax ADD COLUMN tax_scope TEXT;
ALTER TABLE account_tax ADD COLUMN tax_exigibility TEXT;
ALTER TABLE account_tax ADD COLUMN cash_basis_transition_account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_warehouse ADD COLUMN delivery_steps TEXT;
ALTER TABLE stock_warehouse ADD COLUMN reception_steps TEXT;
ALTER TABLE stock_warehouse ADD COLUMN wh_input_stock_loc_id INTEGER REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_warehouse ADD COLUMN wh_output_stock_loc_id INTEGER REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_warehouse ADD COLUMN wh_pack_stock_loc_id INTEGER REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE stock_warehouse ADD COLUMN wh_qc_stock_loc_id INTEGER REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED;

DELETE FROM sync_cursor WHERE model IN ('product.template', 'product.product', 'sale.order', 'purchase.order', 'account.journal', 'account.tax', 'stock.warehouse');
PRAGMA user_version = 8;
COMMIT;
