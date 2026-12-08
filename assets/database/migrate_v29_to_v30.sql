-- V30: retail price lists, historical billed prices and margins.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v30_guard (previous_version INTEGER CHECK(previous_version=29));
INSERT OR ROLLBACK INTO matjari_v30_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v30_guard;
CREATE TABLE product_pricelist_country_group_rel (
 pricelist_id INTEGER NOT NULL REFERENCES product_pricelist(id) DEFERRABLE INITIALLY DEFERRED, country_group_id INTEGER NOT NULL REFERENCES res_country_group(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(pricelist_id,country_group_id)
);
CREATE TABLE sale_order_line_route_rel (
 line_id INTEGER NOT NULL REFERENCES sale_order_line(id) DEFERRABLE INITIALLY DEFERRED, route_id INTEGER NOT NULL REFERENCES stock_route(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(line_id,route_id)
);
ALTER TABLE product_pricelist ADD COLUMN sequence INTEGER;
ALTER TABLE product_pricelist_item ADD COLUMN company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE product_pricelist_item ADD COLUMN currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE product_pricelist_item ADD COLUMN is_plain_discount INTEGER CHECK(is_plain_discount IN(0,1));
ALTER TABLE res_partner_company_settings ADD COLUMN specific_property_product_pricelist INTEGER REFERENCES product_pricelist(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE res_partner_company_settings ADD COLUMN property_product_pricelist INTEGER REFERENCES product_pricelist(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE res_partner_company_settings ADD COLUMN is_pricelist_manually_set INTEGER CHECK(is_pricelist_manually_set IN(0,1));
ALTER TABLE sale_order ADD COLUMN margin TEXT;
ALTER TABLE sale_order ADD COLUMN margin_percent TEXT;
ALTER TABLE sale_order ADD COLUMN document_tax_mode TEXT;
ALTER TABLE sale_order_line ADD COLUMN margin TEXT;
ALTER TABLE sale_order_line ADD COLUMN margin_percent TEXT;
ALTER TABLE sale_order_line ADD COLUMN purchase_price TEXT;
ALTER TABLE sale_order_line ADD COLUMN pricelist_item_id INTEGER REFERENCES product_pricelist_item(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE sale_order_line ADD COLUMN price_reduce_taxexcl TEXT;
ALTER TABLE sale_order_line ADD COLUMN price_reduce_taxinc TEXT;
ALTER TABLE sale_order_line ADD COLUMN qty_invoiced_posted TEXT;
ALTER TABLE sale_order_line ADD COLUMN untaxed_amount_invoiced TEXT;
ALTER TABLE sale_order_line ADD COLUMN untaxed_amount_to_invoice TEXT;
ALTER TABLE sale_order_line ADD COLUMN amount_invoiced TEXT;
ALTER TABLE sale_order_line ADD COLUMN amount_to_invoice TEXT;
ALTER TABLE sale_order_line ADD COLUMN qty_delivered_method TEXT;
ALTER TABLE sale_order_line ADD COLUMN qty_to_deliver TEXT;
ALTER TABLE sale_order_line ADD COLUMN warehouse_id INTEGER REFERENCES stock_warehouse(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE sale_order_line ADD COLUMN invoice_policy TEXT;
ALTER TABLE purchase_order_line ADD COLUMN price_unit_product_uom TEXT;
ALTER TABLE purchase_order_line ADD COLUMN price_unit_discounted TEXT;
ALTER TABLE purchase_order_line ADD COLUMN selected_seller_id INTEGER REFERENCES product_supplierinfo(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE purchase_order_line ADD COLUMN qty_received_method TEXT;
ALTER TABLE purchase_order_line ADD COLUMN qty_received_manual TEXT;
ALTER TABLE purchase_order_line ADD COLUMN qty_to_invoice_raw TEXT;
ALTER TABLE purchase_order_line ADD COLUMN price_subtotal_to_invoice TEXT;
ALTER TABLE purchase_order_line ADD COLUMN non_deductible_tax TEXT;
ALTER TABLE purchase_order_line ADD COLUMN orderpoint_id INTEGER REFERENCES stock_warehouse_orderpoint(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE pos_order ADD COLUMN margin TEXT;
ALTER TABLE pos_order ADD COLUMN margin_percent TEXT;
ALTER TABLE pos_order ADD COLUMN is_total_cost_computed INTEGER CHECK(is_total_cost_computed IN(0,1));
ALTER TABLE pos_order_line ADD COLUMN margin TEXT;
ALTER TABLE pos_order_line ADD COLUMN margin_percent TEXT;
ALTER TABLE pos_order_line ADD COLUMN total_cost TEXT;
ALTER TABLE pos_order_line ADD COLUMN is_total_cost_computed INTEGER CHECK(is_total_cost_computed IN(0,1));
-- Separate sources to avoid counting an invoiced POS sale twice.
CREATE VIEW retail_billed_product_price_history AS
 SELECT l.id AS line_id,m.id AS move_id,m.company_id,m.partner_id,m.move_type,
 m.date,m.invoice_date,l.product_id,l.product_uom_id,l.currency_id,
 l.quantity,l.price_unit,l.discount,l.price_subtotal,l.price_total
 FROM account_move_line l JOIN account_move m ON m.id=l.move_id
 WHERE m.state='posted' AND m.move_type IN ('out_invoice','out_refund','in_invoice','in_refund')
 AND l.display_type='product' AND l.product_id IS NOT NULL;
CREATE VIEW retail_pos_product_price_history AS
 SELECT l.id AS line_id,o.id AS order_id,o.company_id,o.partner_id,o.date_order,
 o.account_move AS linked_invoice_id,o.is_refund,l.refunded_orderline_id,l.product_id,
 l.product_uom_id,COALESCE(l.currency_id,o.currency_id) AS currency_id,l.qty,l.price_unit,
 l.discount,l.price_subtotal,l.price_subtotal_incl,l.total_cost,l.margin,l.margin_percent,l.is_total_cost_computed
 FROM pos_order_line l JOIN pos_order o ON o.id=l.order_id
 WHERE o.state IN ('paid','done');
CREATE INDEX retail_price_history_product_idx ON account_move_line(product_id,move_id);
CREATE INDEX retail_purchase_product_idx ON purchase_order_line(product_id,order_id);
CREATE INDEX retail_sale_product_idx ON sale_order_line(product_id,order_id);
DELETE FROM sync_cursor WHERE model IN ('product.pricelist','product.pricelist.item','res.partner','sale.order','sale.order.line','purchase.order.line','pos.order','pos.order.line');
PRAGMA user_version = 30;
COMMIT;
