-- V16: authorized identity and security metadata snapshots; NOT an authorization engine.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v16_guard (previous_version INTEGER CHECK(previous_version=15));
INSERT OR ROLLBACK INTO matjari_v16_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v16_guard;
CREATE TABLE res_users (
 id INTEGER PRIMARY KEY, partner_id INTEGER NOT NULL REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 active INTEGER CHECK(active IN(0,1)), share INTEGER CHECK(share IN(0,1)),
 lang TEXT, tz TEXT, write_date TEXT
);
CREATE TABLE ir_module_category (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, description TEXT, sequence INTEGER, write_date TEXT
);
CREATE TABLE res_groups_privilege (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, description TEXT, sequence INTEGER,
 category_id INTEGER REFERENCES ir_module_category(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT
);
CREATE TABLE res_groups (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, full_name TEXT, comment TEXT, sequence INTEGER,
 share INTEGER CHECK(share IN(0,1)), privilege_id INTEGER REFERENCES res_groups_privilege(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT
);
CREATE TABLE res_company_users_rel (
 user_id INTEGER NOT NULL REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, cid INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(user_id,cid)
);
CREATE TABLE res_groups_users_rel (
 uid INTEGER NOT NULL REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, gid INTEGER NOT NULL REFERENCES res_groups(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(uid,gid)
);
CREATE TABLE res_groups_implied_rel (
 gid INTEGER NOT NULL REFERENCES res_groups(id) DEFERRABLE INITIALLY DEFERRED, hid INTEGER NOT NULL REFERENCES res_groups(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(gid,hid)
);
CREATE TABLE res_users_effective_group_snapshot (
 user_id INTEGER NOT NULL REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, group_id INTEGER NOT NULL REFERENCES res_groups(id) DEFERRABLE INITIALLY DEFERRED, fetched_at TEXT NOT NULL,
 PRIMARY KEY(user_id,group_id)
);
CREATE TABLE ir_model (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, model TEXT NOT NULL UNIQUE,
 transient INTEGER CHECK(transient IN(0,1)), write_date TEXT
);
CREATE TABLE ir_access (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, active INTEGER CHECK(active IN(0,1)),
 model_id INTEGER NOT NULL REFERENCES ir_model(id) DEFERRABLE INITIALLY DEFERRED, group_id INTEGER REFERENCES res_groups(id) DEFERRABLE INITIALLY DEFERRED,
 operation TEXT NOT NULL, domain TEXT, kind TEXT CHECK(kind IN('permission','restriction')),
 for_read INTEGER CHECK(for_read IN(0,1)), for_write INTEGER CHECK(for_write IN(0,1)),
 for_create INTEGER CHECK(for_create IN(0,1)), for_unlink INTEGER CHECK(for_unlink IN(0,1)),
 write_date TEXT
);
CREATE INDEX ir_access_model_group_idx ON ir_access(model_id,group_id);
CREATE TABLE ir_module_module (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE, state TEXT, latest_version TEXT,
 category_id INTEGER REFERENCES ir_module_category(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT
);
-- Local, server-confirmed model capability snapshot; missing/expired entries are unknown.
CREATE TABLE model_capability_snapshot (
 user_id INTEGER NOT NULL REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, model TEXT NOT NULL,
 can_read INTEGER NOT NULL CHECK(can_read IN(0,1)), can_write INTEGER NOT NULL CHECK(can_write IN(0,1)),
 can_create INTEGER NOT NULL CHECK(can_create IN(0,1)), can_unlink INTEGER NOT NULL CHECK(can_unlink IN(0,1)),
 fetched_at TEXT NOT NULL, expires_at TEXT NOT NULL,
 PRIMARY KEY(user_id,company_id,model)
);
DELETE FROM sync_cursor WHERE model IN ('res.users','res.groups','res.groups.privilege','ir.module.category','ir.model','ir.access','ir.module.module');
PRAGMA user_version = 16;
COMMIT;
