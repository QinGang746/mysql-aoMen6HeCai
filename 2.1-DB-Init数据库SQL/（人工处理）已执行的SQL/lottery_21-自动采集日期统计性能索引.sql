-- 自动采集（数据源 / 手动采集）左侧日期统计性能索引
-- 背景：日期导航 dayNavData 对 prediction_record 做三次聚合：
--   1) MIN(draw_date)
--   2) GROUP BY draw_date 的条数（原 LEFT JOIN platform_info 过滤停用平台）
--   3) GROUP BY draw_date 的 MIN(issue_number)
-- 原有索引以 deleted_at + predict_type 开头，draw_date 无法直接用于分组，5.6 万行时冷缓存单次要 3s+。
-- 新增两个覆盖索引后，三处聚合都可只扫索引（实测热缓存 1.25s → 0.17s）。
-- 仅加索引，不改数据；可重复执行前先确认索引不存在（见下方查询）。

-- 执行前检查（返回为空表示未创建）：
-- SELECT INDEX_NAME FROM information_schema.STATISTICS
--  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'prediction_record'
--    AND INDEX_NAME IN ('idx_alive_date_platform', 'idx_alive_date_issue')
--  GROUP BY INDEX_NAME;

ALTER TABLE prediction_record
  ADD INDEX idx_alive_date_platform (deleted_at, draw_date, platform_id),
  ADD INDEX idx_alive_date_issue (deleted_at, draw_date, issue_number);

ANALYZE TABLE prediction_record;
