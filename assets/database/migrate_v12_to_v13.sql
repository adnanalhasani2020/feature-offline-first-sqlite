-- V13: attachment metadata, product media and product tags.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v13_guard (previous_version INTEGER CHECK(previous_version=12));
INSERT OR ROLLBACK INTO matjari_v13_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v13_guard;
CREATE TABLE ir_attachment (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, description TEXT,
 res_model TEXT, res_id INTEGER, res_field TEXT,
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 type TEXT CHECK(type IN('url','binary')), url TEXT, mimetype TEXT,
 file_size INTEGER CHECK(file_size>=0), checksum TEXT,
 public INTEGER CHECK(public IN(0,1)), write_date TEXT, fetched_at TEXT NOT NULL
);
CREATE INDEX attachment_resource_idx ON ir_attachment(res_model,res_id);
CREATE TABLE attachment_local_cache (
 attachment_id INTEGER PRIMARY KEY REFERENCES ir_attachment(id) ON DELETE CASCADE,
 local_key TEXT NOT NULL UNIQUE, byte_count INTEGER NOT NULL CHECK(byte_count>=0),
 verified_checksum TEXT, fetched_at TEXT NOT NULL
);
CREATE TABLE product_document (
 id INTEGER PRIMARY KEY,
 ir_attachment_id INTEGER NOT NULL REFERENCES ir_attachment(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 active INTEGER CHECK(active IN(0,1)), sequence INTEGER, write_date TEXT
);
CREATE INDEX product_document_attachment_idx ON product_document(ir_attachment_id);
CREATE TABLE product_image (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, sequence INTEGER,
 product_tmpl_id INTEGER REFERENCES product_template(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 video_url TEXT, type TEXT CHECK(type IN('primary','secondary')), write_date TEXT
);
CREATE INDEX product_image_template_idx ON product_image(product_tmpl_id,sequence);
CREATE TABLE product_image_local_cache (
 image_id INTEGER PRIMARY KEY REFERENCES product_image(id) ON DELETE CASCADE,
 image_512 BLOB, fetched_at TEXT NOT NULL, source_write_date TEXT
);
CREATE TABLE product_tag (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, sequence INTEGER, color TEXT, write_date TEXT
);
CREATE TABLE product_tag_product_template_rel (
 product_tag_id INTEGER NOT NULL REFERENCES product_tag(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 product_tmpl_id INTEGER NOT NULL REFERENCES product_template(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 PRIMARY KEY(product_tag_id,product_tmpl_id)
);
CREATE TABLE product_tag_product_product_rel (
 product_tag_id INTEGER NOT NULL REFERENCES product_tag(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 product_id INTEGER NOT NULL REFERENCES product_product(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 PRIMARY KEY(product_tag_id,product_id)
);
DELETE FROM sync_cursor WHERE model IN ('ir.attachment','product.document','product.image','product.tag','product.template','product.product','loyalty.rule','loyalty.reward');
PRAGMA user_version = 13;
COMMIT;
