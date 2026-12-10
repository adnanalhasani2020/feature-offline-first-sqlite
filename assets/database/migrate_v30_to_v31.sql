-- V31: merchant-only scope; retain commercial and shared accounting/POS tables.
-- Abort on project data or pending related writes; never discard unsynchronized work.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v31_guard (previous_version INTEGER CHECK(previous_version=30), has_excluded_data INTEGER CHECK(has_excluded_data=0));
INSERT OR ROLLBACK INTO matjari_v31_guard SELECT user_version, CASE WHEN EXISTS(SELECT 1 FROM project_project_project_tags_rel)
 OR EXISTS(SELECT 1 FROM project_task_tags_rel)
 OR EXISTS(SELECT 1 FROM project_task_type_rel)
 OR EXISTS(SELECT 1 FROM project_task_user_rel)
 OR EXISTS(SELECT 1 FROM task_dependencies_rel)
 OR EXISTS(SELECT 1 FROM project_task)
 OR EXISTS(SELECT 1 FROM project_milestone)
 OR EXISTS(SELECT 1 FROM project_update)
 OR EXISTS(SELECT 1 FROM project_project)
 OR EXISTS(SELECT 1 FROM project_task_type)
 OR EXISTS(SELECT 1 FROM project_project_stage)
 OR EXISTS(SELECT 1 FROM project_task_recurrence)
 OR EXISTS(SELECT 1 FROM project_tags)
 OR EXISTS(SELECT 1 FROM account_analytic_line WHERE project_id IS NOT NULL OR task_id IS NOT NULL OR parent_task_id IS NOT NULL OR milestone_id IS NOT NULL OR readonly_timesheet IS NOT NULL OR encoding_uom_id IS NOT NULL OR is_so_line_edited IS NOT NULL OR allow_billable IS NOT NULL)
 OR EXISTS(SELECT 1 FROM sale_order_line WHERE project_id IS NOT NULL OR task_id IS NOT NULL)
 OR EXISTS(SELECT 1 FROM product_template WHERE project_id IS NOT NULL OR project_template_id IS NOT NULL OR task_template_id IS NOT NULL OR service_tracking IS NOT NULL)
 OR EXISTS(SELECT 1 FROM outbox WHERE state <> 'accepted' AND (model IN ('project.project','project.project.stage','project.task','project.task.type','project.task.recurrence','project.tags','project.milestone','project.update','account.analytic.line','sale.order.line','product.template')))  THEN 1 ELSE 0 END FROM pragma_user_version;
DROP TABLE matjari_v31_guard;
DROP INDEX analytic_line_project_task_idx;
ALTER TABLE account_analytic_line DROP COLUMN project_id;
ALTER TABLE account_analytic_line DROP COLUMN task_id;
ALTER TABLE account_analytic_line DROP COLUMN parent_task_id;
ALTER TABLE account_analytic_line DROP COLUMN milestone_id;
ALTER TABLE account_analytic_line DROP COLUMN readonly_timesheet;
ALTER TABLE account_analytic_line DROP COLUMN encoding_uom_id;
ALTER TABLE account_analytic_line DROP COLUMN is_so_line_edited;
ALTER TABLE account_analytic_line DROP COLUMN allow_billable;
ALTER TABLE sale_order_line DROP COLUMN project_id;
ALTER TABLE sale_order_line DROP COLUMN task_id;
ALTER TABLE product_template DROP COLUMN project_id;
ALTER TABLE product_template DROP COLUMN project_template_id;
ALTER TABLE product_template DROP COLUMN task_template_id;
ALTER TABLE product_template DROP COLUMN service_tracking;
DROP TABLE project_project_project_tags_rel;
DROP TABLE project_task_tags_rel;
DROP TABLE project_task_type_rel;
DROP TABLE project_task_user_rel;
DROP TABLE task_dependencies_rel;
DROP TABLE project_task;
DROP TABLE project_milestone;
DROP TABLE project_update;
DROP TABLE project_project;
DROP TABLE project_task_type;
DROP TABLE project_project_stage;
DROP TABLE project_task_recurrence;
DROP TABLE project_tags;
DELETE FROM sync_cursor WHERE model IN ('project.project','project.project.stage','project.task','project.task.type','project.task.recurrence','project.tags','project.milestone','project.update','account.analytic.line','sale.order.line','product.template');
PRAGMA user_version = 31;
COMMIT;
