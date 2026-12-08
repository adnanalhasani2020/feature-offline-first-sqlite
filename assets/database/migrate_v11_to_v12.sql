-- V12: loyalty programs and authorized server snapshots.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v12_guard (previous_version INTEGER CHECK(previous_version=11));
INSERT OR ROLLBACK INTO matjari_v12_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v12_guard;
CREATE TABLE loyalty_program (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, active INTEGER CHECK(active IN(0,1)), sequence INTEGER,
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
 program_type TEXT, date_from TEXT, date_to TEXT, limit_usage INTEGER CHECK(limit_usage IN(0,1)),
 max_usage INTEGER, once_per_user INTEGER CHECK(once_per_user IN(0,1)),
 applies_on TEXT, trigger TEXT, portal_point_name TEXT, expire_after INTEGER, write_date TEXT
);
CREATE TABLE loyalty_rule (
 id INTEGER PRIMARY KEY, program_id INTEGER NOT NULL REFERENCES loyalty_program(id) DEFERRABLE INITIALLY DEFERRED, active INTEGER CHECK(active IN(0,1)),
 product_category_id INTEGER REFERENCES product_category(id) DEFERRABLE INITIALLY DEFERRED, product_tag_id INTEGER, product_domain TEXT,
 reward_point_amount TEXT, reward_point_split INTEGER CHECK(reward_point_split IN(0,1)),
 reward_point_mode TEXT, minimum_qty INTEGER, minimum_amount TEXT, minimum_amount_tax_mode TEXT,
 mode TEXT, code TEXT, write_date TEXT
);
CREATE TABLE loyalty_reward (
 id INTEGER PRIMARY KEY, program_id INTEGER NOT NULL REFERENCES loyalty_program(id) DEFERRABLE INITIALLY DEFERRED, active INTEGER CHECK(active IN(0,1)),
 description TEXT, reward_type TEXT, discount TEXT, discount_mode TEXT, discount_applicability TEXT,
 discount_product_domain TEXT, discount_product_category_id INTEGER REFERENCES product_category(id) DEFERRABLE INITIALLY DEFERRED,
 discount_product_tag_id INTEGER, discount_max_amount TEXT,
 discount_line_product_id INTEGER REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, reward_product_id INTEGER REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED,
 reward_product_tag_id INTEGER, reward_product_qty INTEGER, reward_product_uom_id INTEGER REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED,
 required_points TEXT, clear_wallet INTEGER CHECK(clear_wallet IN(0,1)), write_date TEXT
);
CREATE TABLE loyalty_card (
 id INTEGER PRIMARY KEY, program_id INTEGER NOT NULL REFERENCES loyalty_program(id) DEFERRABLE INITIALLY DEFERRED, partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
 points TEXT, expiration_date TEXT, active INTEGER CHECK(active IN(0,1)), use_count INTEGER,
 write_date TEXT, fetched_at TEXT NOT NULL
);
CREATE TABLE loyalty_history (
 id INTEGER PRIMARY KEY, card_id INTEGER NOT NULL REFERENCES loyalty_card(id) DEFERRABLE INITIALLY DEFERRED,
 linked_loyalty_history_id INTEGER REFERENCES loyalty_history(id) DEFERRABLE INITIALLY DEFERRED, description TEXT NOT NULL,
 issued TEXT, used TEXT, points_changed_date TEXT NOT NULL, expiration_date TEXT,
 order_model TEXT, order_id INTEGER, write_date TEXT
);
CREATE INDEX loyalty_history_card_date_idx ON loyalty_history(card_id,points_changed_date);
CREATE TABLE loyalty_program_pricelist_rel (program_id INTEGER NOT NULL REFERENCES loyalty_program(id) DEFERRABLE INITIALLY DEFERRED, pricelist_id INTEGER NOT NULL REFERENCES product_pricelist(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(program_id,pricelist_id));
CREATE TABLE loyalty_rule_product_rel (rule_id INTEGER NOT NULL REFERENCES loyalty_rule(id) DEFERRABLE INITIALLY DEFERRED, product_id INTEGER NOT NULL REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(rule_id,product_id));
CREATE TABLE loyalty_reward_discount_product_rel (reward_id INTEGER NOT NULL REFERENCES loyalty_reward(id) DEFERRABLE INITIALLY DEFERRED, product_id INTEGER NOT NULL REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(reward_id,product_id));
CREATE TABLE loyalty_reward_product_rel (reward_id INTEGER NOT NULL REFERENCES loyalty_reward(id) DEFERRABLE INITIALLY DEFERRED, product_id INTEGER NOT NULL REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(reward_id,product_id));
ALTER TABLE sale_order_line ADD COLUMN is_reward_line INTEGER CHECK(is_reward_line IN(0,1));
ALTER TABLE sale_order_line ADD COLUMN reward_id INTEGER REFERENCES loyalty_reward(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE sale_order_line ADD COLUMN coupon_id INTEGER REFERENCES loyalty_card(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE sale_order_line ADD COLUMN reward_identifier_code TEXT;
ALTER TABLE sale_order_line ADD COLUMN points_cost TEXT;
ALTER TABLE pos_order_line ADD COLUMN is_reward_line INTEGER CHECK(is_reward_line IN(0,1));
ALTER TABLE pos_order_line ADD COLUMN reward_id INTEGER REFERENCES loyalty_reward(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE pos_order_line ADD COLUMN card_id INTEGER REFERENCES loyalty_card(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE pos_order_line ADD COLUMN points_cost TEXT;
DELETE FROM sync_cursor WHERE model IN ('loyalty.program','loyalty.rule','loyalty.reward','loyalty.card','loyalty.history','sale.order.line','pos.order.line');
PRAGMA user_version = 12;
COMMIT;
