-- V33: merchant loyalty, coupons, gift cards and channel eligibility.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v33_guard(previous_version INTEGER CHECK(previous_version=32));
INSERT OR ROLLBACK INTO matjari_v33_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v33_guard;
CREATE TABLE sale_order_coupon_points (
 id INTEGER PRIMARY KEY, order_id INTEGER NOT NULL REFERENCES sale_order(id) DEFERRABLE INITIALLY DEFERRED,
 coupon_id INTEGER NOT NULL REFERENCES loyalty_card(id) DEFERRABLE INITIALLY DEFERRED,
 points TEXT NOT NULL, write_date TEXT
);
-- Local projections of Odoo many2many fields, not physical server SQL names.
CREATE TABLE loyalty_program_partner_rel (program_id INTEGER NOT NULL REFERENCES loyalty_program(id) DEFERRABLE INITIALLY DEFERRED, partner_id INTEGER NOT NULL REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(program_id,partner_id));
CREATE TABLE loyalty_program_pos_config_rel (program_id INTEGER NOT NULL REFERENCES loyalty_program(id) DEFERRABLE INITIALLY DEFERRED, config_id INTEGER NOT NULL REFERENCES pos_config(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(program_id,config_id));
CREATE TABLE sale_order_applied_coupon_rel (order_id INTEGER NOT NULL REFERENCES sale_order(id) DEFERRABLE INITIALLY DEFERRED, coupon_id INTEGER NOT NULL REFERENCES loyalty_card(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(order_id,coupon_id));
CREATE TABLE sale_order_code_enabled_rule_rel (order_id INTEGER NOT NULL REFERENCES sale_order(id) DEFERRABLE INITIALLY DEFERRED, rule_id INTEGER NOT NULL REFERENCES loyalty_rule(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(order_id,rule_id));
CREATE TABLE loyalty_reward_all_discount_product_rel (reward_id INTEGER NOT NULL REFERENCES loyalty_reward(id) DEFERRABLE INITIALLY DEFERRED, product_id INTEGER NOT NULL REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(reward_id,product_id));
ALTER TABLE loyalty_program ADD COLUMN currency_symbol TEXT;
ALTER TABLE loyalty_program ADD COLUMN total_order_count INTEGER;
ALTER TABLE loyalty_program ADD COLUMN coupon_count INTEGER;
ALTER TABLE loyalty_program ADD COLUMN portal_visible INTEGER CHECK(portal_visible IN(0,1));
ALTER TABLE loyalty_program ADD COLUMN is_nominative INTEGER CHECK(is_nominative IN(0,1));
ALTER TABLE loyalty_program ADD COLUMN is_payment_program INTEGER CHECK(is_payment_program IN(0,1));
ALTER TABLE loyalty_program ADD COLUMN payment_program_discount_product_id INTEGER REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE loyalty_program ADD COLUMN sale_ok INTEGER CHECK(sale_ok IN(0,1));
ALTER TABLE loyalty_program ADD COLUMN pos_ok INTEGER CHECK(pos_ok IN(0,1));
ALTER TABLE loyalty_program ADD COLUMN ecommerce_ok INTEGER CHECK(ecommerce_ok IN(0,1));
ALTER TABLE loyalty_program ADD COLUMN order_count INTEGER;
ALTER TABLE loyalty_program ADD COLUMN pos_order_count INTEGER;
ALTER TABLE loyalty_card ADD COLUMN code TEXT;
ALTER TABLE loyalty_card ADD COLUMN company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE loyalty_card ADD COLUMN currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE loyalty_card ADD COLUMN program_type TEXT;
ALTER TABLE loyalty_card ADD COLUMN point_name TEXT;
ALTER TABLE loyalty_card ADD COLUMN points_display TEXT;
ALTER TABLE loyalty_rule ADD COLUMN program_type TEXT;
ALTER TABLE loyalty_rule ADD COLUMN company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE loyalty_rule ADD COLUMN currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE loyalty_rule ADD COLUMN reward_point_name TEXT;
ALTER TABLE loyalty_reward ADD COLUMN program_type TEXT;
ALTER TABLE loyalty_reward ADD COLUMN company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE loyalty_reward ADD COLUMN currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE loyalty_reward ADD COLUMN is_global_discount INTEGER CHECK(is_global_discount IN(0,1));
ALTER TABLE loyalty_reward ADD COLUMN multi_product INTEGER CHECK(multi_product IN(0,1));
ALTER TABLE loyalty_reward ADD COLUMN point_name TEXT;
ALTER TABLE loyalty_reward ADD COLUMN reward_product_domain TEXT;
ALTER TABLE sale_order ADD COLUMN reward_amount TEXT;
ALTER TABLE sale_order ADD COLUMN gift_card_count INTEGER;
ALTER TABLE pos_order ADD COLUMN applied_codes TEXT;
ALTER TABLE pos_order ADD COLUMN active_rewards TEXT;
ALTER TABLE pos_order ADD COLUMN active_payment_programs TEXT;
ALTER TABLE pos_order ADD COLUMN disabled_program_ids TEXT;
ALTER TABLE pos_order_line ADD COLUMN gift_card_vals TEXT;
CREATE INDEX loyalty_card_code_idx ON loyalty_card(code);
CREATE INDEX loyalty_card_partner_program_idx ON loyalty_card(partner_id,program_id);
CREATE INDEX sale_order_coupon_points_order_idx ON sale_order_coupon_points(order_id);
CREATE INDEX loyalty_program_channel_idx ON loyalty_program(active,sale_ok,pos_ok,ecommerce_ok);
DELETE FROM sync_cursor WHERE model IN ('loyalty.program','loyalty.card','loyalty.rule','loyalty.reward','sale.order','sale.order.coupon.points','pos.order','pos.order.line');
PRAGMA user_version = 33;
COMMIT;
