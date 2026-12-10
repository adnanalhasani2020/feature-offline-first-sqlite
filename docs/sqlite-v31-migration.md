# V31 — merchant scope

Remove the 13 V27 project/task tables and 14 project-specific columns from shared tables. Preserve analytical accounting, employee snapshots, POS roles, expenses, CRM, delivery, ecommerce, payments, messaging and synchronization. Historical migrations remain unchanged. Upgrade requires SQLite 3.35+ (DROP COLUMN). Migration rolls back if project data, excluded field values, or non-accepted related outbox operations exist; back up and resolve these before retrying. This is a local projection change, not an Odoo server deletion.
