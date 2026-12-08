-- V26: CRM and marketing attribution snapshots.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v26_guard (previous_version INTEGER CHECK(previous_version=25));
INSERT OR ROLLBACK INTO matjari_v26_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v26_guard;
CREATE TABLE crm_stage (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, sequence INTEGER, is_won INTEGER CHECK(is_won IN(0,1)), rotting_threshold_days INTEGER,
 requirements TEXT, fold INTEGER CHECK(fold IN(0,1)), write_date TEXT
);
CREATE TABLE crm_lost_reason (id INTEGER PRIMARY KEY, name TEXT NOT NULL, active INTEGER CHECK(active IN(0,1)), write_date TEXT);
CREATE TABLE crm_tag (id INTEGER PRIMARY KEY, name TEXT NOT NULL, color INTEGER, write_date TEXT);
CREATE TABLE crm_recurring_plan (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, number_of_months INTEGER NOT NULL CHECK(number_of_months>=0), active INTEGER CHECK(active IN(0,1)), sequence INTEGER, write_date TEXT
);
CREATE TABLE crm_team_member (
 id INTEGER PRIMARY KEY, crm_team_id INTEGER NOT NULL REFERENCES crm_team(id) DEFERRABLE INITIALLY DEFERRED, user_id INTEGER NOT NULL REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, active INTEGER CHECK(active IN(0,1)),
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, assignment_enabled INTEGER CHECK(assignment_enabled IN(0,1)), assignment_max INTEGER,
 assignment_rules TEXT, lead_day_count INTEGER, lead_month_count INTEGER, write_date TEXT, fetched_at TEXT NOT NULL
);
CREATE TABLE utm_stage (id INTEGER PRIMARY KEY, name TEXT NOT NULL, sequence INTEGER, write_date TEXT);
CREATE TABLE utm_tag (id INTEGER PRIMARY KEY, name TEXT NOT NULL, color INTEGER, write_date TEXT);
CREATE TABLE utm_campaign (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, title TEXT NOT NULL, active INTEGER CHECK(active IN(0,1)), user_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED,
 stage_id INTEGER REFERENCES utm_stage(id) DEFERRABLE INITIALLY DEFERRED, is_auto_campaign INTEGER CHECK(is_auto_campaign IN(0,1)), color INTEGER, write_date TEXT
);
CREATE TABLE utm_medium (id INTEGER PRIMARY KEY, name TEXT NOT NULL, active INTEGER CHECK(active IN(0,1)), write_date TEXT);
CREATE TABLE utm_source (id INTEGER PRIMARY KEY, name TEXT NOT NULL, write_date TEXT);
CREATE TABLE crm_lead (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, user_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, team_id INTEGER REFERENCES crm_team(id) DEFERRABLE INITIALLY DEFERRED,
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, company_currency INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
 stage_id INTEGER REFERENCES crm_stage(id) DEFERRABLE INITIALLY DEFERRED, lost_reason_id INTEGER REFERENCES crm_lost_reason(id) DEFERRABLE INITIALLY DEFERRED, type TEXT CHECK(type IN('lead','opportunity')),
 active INTEGER CHECK(active IN(0,1)), priority TEXT, color INTEGER, description TEXT, referred TEXT, contact_name TEXT, partner_name TEXT,
 function TEXT, email_from TEXT, phone TEXT, website TEXT, expected_revenue TEXT, prorated_revenue TEXT,
 recurring_revenue TEXT, recurring_plan INTEGER REFERENCES crm_recurring_plan(id) DEFERRABLE INITIALLY DEFERRED, recurring_revenue_monthly TEXT,
 recurring_revenue_monthly_prorated TEXT, recurring_revenue_prorated TEXT, probability TEXT, automated_probability TEXT,
 is_automated_probability INTEGER CHECK(is_automated_probability IN(0,1)), won_status TEXT CHECK(won_status IN('won','lost','pending')),
 date_closed TEXT, date_open TEXT, date_last_stage_update TEXT, date_conversion TEXT, date_deadline TEXT,
 day_open TEXT, day_close TEXT, campaign_id INTEGER REFERENCES utm_campaign(id) DEFERRABLE INITIALLY DEFERRED, medium_id INTEGER REFERENCES utm_medium(id) DEFERRABLE INITIALLY DEFERRED, source_id INTEGER REFERENCES utm_source(id) DEFERRABLE INITIALLY DEFERRED,
 sale_amount_total TEXT, quotation_count INTEGER, sale_order_count INTEGER, write_date TEXT, fetched_at TEXT NOT NULL
);
CREATE TABLE crm_stage_team_rel (left_id INTEGER NOT NULL REFERENCES crm_stage(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES crm_team(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE crm_tag_rel (left_id INTEGER NOT NULL REFERENCES crm_lead(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES crm_tag(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE sale_order_tag_rel (left_id INTEGER NOT NULL REFERENCES sale_order(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES crm_tag(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE utm_tag_rel (left_id INTEGER NOT NULL REFERENCES utm_tag(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES utm_campaign(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
ALTER TABLE crm_team ADD COLUMN use_leads INTEGER CHECK(use_leads IN(0,1));
ALTER TABLE crm_team ADD COLUMN use_opportunities INTEGER CHECK(use_opportunities IN(0,1));
ALTER TABLE crm_team ADD COLUMN assignment_enabled INTEGER CHECK(assignment_enabled IN(0,1));
ALTER TABLE crm_team ADD COLUMN assignment_auto_enabled INTEGER CHECK(assignment_auto_enabled IN(0,1));
ALTER TABLE crm_team ADD COLUMN assignment_optout INTEGER CHECK(assignment_optout IN(0,1));
ALTER TABLE crm_team ADD COLUMN assignment_max INTEGER;
ALTER TABLE sale_order ADD COLUMN opportunity_id INTEGER REFERENCES crm_lead(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE sale_order ADD COLUMN campaign_id INTEGER REFERENCES utm_campaign(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE sale_order ADD COLUMN medium_id INTEGER REFERENCES utm_medium(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE sale_order ADD COLUMN source_id INTEGER REFERENCES utm_source(id) DEFERRABLE INITIALLY DEFERRED;
CREATE INDEX crm_lead_company_stage_idx ON crm_lead(company_id,stage_id);
CREATE INDEX crm_lead_partner_idx ON crm_lead(partner_id);
CREATE INDEX crm_lead_user_deadline_idx ON crm_lead(user_id,date_deadline);
CREATE INDEX sale_order_opportunity_idx ON sale_order(opportunity_id);
DELETE FROM sync_cursor WHERE model IN ('crm.stage','crm.lost.reason','crm.tag','crm.recurring.plan','crm.team.member','crm.team','crm.lead','utm.stage','utm.tag','utm.campaign','utm.medium','utm.source','sale.order');
PRAGMA user_version = 26;
COMMIT;
