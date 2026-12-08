-- V25: permission-scoped conversations and business activity snapshots.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v25_guard (previous_version INTEGER CHECK(previous_version=24));
INSERT OR ROLLBACK INTO matjari_v25_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v25_guard;
CREATE TABLE discuss_category (id INTEGER PRIMARY KEY, name TEXT NOT NULL, sequence INTEGER, write_date TEXT);
CREATE TABLE mail_guest (id INTEGER PRIMARY KEY, name TEXT NOT NULL, write_date TEXT);
CREATE TABLE mail_message_subtype (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, description TEXT, internal INTEGER CHECK(internal IN(0,1)), parent_id INTEGER REFERENCES mail_message_subtype(id) DEFERRABLE INITIALLY DEFERRED,
 relation_field TEXT, res_model TEXT, "default" INTEGER CHECK("default" IN(0,1)), sequence INTEGER, hidden INTEGER CHECK(hidden IN(0,1)), write_date TEXT
);
CREATE TABLE mail_activity_type (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, summary TEXT, sequence INTEGER, active INTEGER CHECK(active IN(0,1)),
 delay_count INTEGER, delay_unit TEXT, delay_from TEXT, icon TEXT, decoration_type TEXT, res_model TEXT,
 suggested_next_type_id INTEGER REFERENCES mail_activity_type(id) DEFERRABLE INITIALLY DEFERRED, category TEXT, default_user_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED,
 default_role_id INTEGER, default_note TEXT, write_date TEXT
);
CREATE TABLE discuss_channel (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, active INTEGER CHECK(active IN(0,1)), channel_type TEXT, is_readonly INTEGER CHECK(is_readonly IN(0,1)),
 description TEXT, discuss_category_id INTEGER REFERENCES discuss_category(id) DEFERRABLE INITIALLY DEFERRED, parent_channel_id INTEGER REFERENCES discuss_channel(id) DEFERRABLE INITIALLY DEFERRED,
 from_message_id INTEGER REFERENCES mail_message(id) DEFERRABLE INITIALLY DEFERRED, group_public_id INTEGER REFERENCES res_groups(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT, fetched_at TEXT NOT NULL
);
CREATE TABLE mail_message (
 id INTEGER PRIMARY KEY, subject TEXT, date TEXT, body TEXT, preview TEXT, parent_id INTEGER REFERENCES mail_message(id) DEFERRABLE INITIALLY DEFERRED,
 model TEXT, res_id INTEGER, record_company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, message_type TEXT,
 subtype_id INTEGER REFERENCES mail_message_subtype(id) DEFERRABLE INITIALLY DEFERRED, mail_activity_type_id INTEGER REFERENCES mail_activity_type(id) DEFERRABLE INITIALLY DEFERRED,
 is_internal INTEGER CHECK(is_internal IN(0,1)), author_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, author_guest_id INTEGER REFERENCES mail_guest(id) DEFERRABLE INITIALLY DEFERRED,
 pinned_at TEXT, write_date TEXT, fetched_at TEXT NOT NULL
);
CREATE TABLE discuss_channel_member (
 id INTEGER PRIMARY KEY, channel_id INTEGER NOT NULL REFERENCES discuss_channel(id) DEFERRABLE INITIALLY DEFERRED, partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, guest_id INTEGER REFERENCES mail_guest(id) DEFERRABLE INITIALLY DEFERRED,
 channel_role TEXT, write_date TEXT
);
-- Only the authenticated member's read/mute preferences are stored here.
CREATE TABLE discuss_member_self_snapshot (
 member_id INTEGER PRIMARY KEY REFERENCES discuss_channel_member(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 user_id INTEGER NOT NULL REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, is_favorite INTEGER CHECK(is_favorite IN(0,1)), seen_message_id INTEGER REFERENCES mail_message(id) DEFERRABLE INITIALLY DEFERRED,
 new_message_separator INTEGER, message_unread_counter INTEGER, is_unread INTEGER CHECK(is_unread IN(0,1)),
 custom_notifications TEXT, mute_until_dt TEXT, is_pinned INTEGER CHECK(is_pinned IN(0,1)), unpin_dt TEXT,
 last_interest_dt TEXT, last_seen_dt TEXT, fetched_at TEXT NOT NULL
);
CREATE TABLE mail_notification (
 id INTEGER PRIMARY KEY, mail_message_id INTEGER NOT NULL REFERENCES mail_message(id) DEFERRABLE INITIALLY DEFERRED, author_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
 res_partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, notification_type TEXT, notification_status TEXT,
 is_read INTEGER CHECK(is_read IN(0,1)), read_date TEXT, failure_type TEXT, write_date TEXT
);
CREATE TABLE mail_message_reaction (
 id INTEGER PRIMARY KEY, message_id INTEGER NOT NULL REFERENCES mail_message(id) DEFERRABLE INITIALLY DEFERRED, content TEXT NOT NULL,
 partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, guest_id INTEGER REFERENCES mail_guest(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT
);
CREATE TABLE mail_followers (
 id INTEGER PRIMARY KEY, res_model TEXT NOT NULL, res_id INTEGER, partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT,
 UNIQUE(res_model,res_id,partner_id)
);
CREATE TABLE mail_activity_plan (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, active INTEGER CHECK(active IN(0,1)),
 res_model_id INTEGER REFERENCES ir_model(id) DEFERRABLE INITIALLY DEFERRED, res_model TEXT, write_date TEXT
);
CREATE TABLE mail_activity_plan_template (
 id INTEGER PRIMARY KEY, plan_id INTEGER NOT NULL REFERENCES mail_activity_plan(id) DEFERRABLE INITIALLY DEFERRED, sequence INTEGER,
 activity_type_id INTEGER REFERENCES mail_activity_type(id) DEFERRABLE INITIALLY DEFERRED, delay_count INTEGER, delay_unit TEXT, delay_from TEXT,
 summary TEXT, responsible_type TEXT, responsible_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, role_id INTEGER, note TEXT, write_date TEXT
);
CREATE TABLE mail_activity (
 id INTEGER PRIMARY KEY, res_model_id INTEGER REFERENCES ir_model(id) DEFERRABLE INITIALLY DEFERRED, res_model TEXT, res_id INTEGER, res_name TEXT,
 activity_type_id INTEGER REFERENCES mail_activity_type(id) DEFERRABLE INITIALLY DEFERRED, activity_plan_id INTEGER REFERENCES mail_activity_plan(id) DEFERRABLE INITIALLY DEFERRED,
 activity_template_id INTEGER REFERENCES mail_activity_plan_template(id) DEFERRABLE INITIALLY DEFERRED, summary TEXT, note TEXT, date_deadline TEXT NOT NULL,
 date_done TEXT, feedback TEXT, automated INTEGER CHECK(automated IN(0,1)), user_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, role_id INTEGER,
 state TEXT, active INTEGER CHECK(active IN(0,1)), write_date TEXT, fetched_at TEXT NOT NULL
);
CREATE TABLE mail_message_self_snapshot (
 message_id INTEGER PRIMARY KEY REFERENCES mail_message(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 user_id INTEGER NOT NULL REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, is_bookmarked INTEGER CHECK(is_bookmarked IN(0,1)), needaction INTEGER CHECK(needaction IN(0,1)), fetched_at TEXT NOT NULL
);
CREATE TABLE message_attachment_rel (left_id INTEGER NOT NULL REFERENCES mail_message(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES ir_attachment(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE mail_message_recipient_rel (left_id INTEGER NOT NULL REFERENCES mail_message(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE mail_followers_subtype_rel (left_id INTEGER NOT NULL REFERENCES mail_followers(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES mail_message_subtype(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE activity_attachment_rel (left_id INTEGER NOT NULL REFERENCES mail_activity(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES ir_attachment(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE INDEX mail_message_document_idx ON mail_message(model,res_id,date);
CREATE INDEX mail_message_parent_idx ON mail_message(parent_id);
CREATE INDEX discuss_member_channel_idx ON discuss_channel_member(channel_id);
CREATE INDEX mail_notification_recipient_idx ON mail_notification(res_partner_id,is_read);
CREATE INDEX mail_activity_user_deadline_idx ON mail_activity(user_id,date_deadline);
CREATE INDEX mail_activity_document_idx ON mail_activity(res_model,res_id);
DELETE FROM sync_cursor WHERE model IN ('discuss.category','discuss.channel','discuss.channel.member','mail.guest','mail.message','mail.message.subtype','mail.notification','mail.message.reaction','mail.followers','mail.activity','mail.activity.type','mail.activity.plan','mail.activity.plan.template');
PRAGMA user_version = 25;
COMMIT;
