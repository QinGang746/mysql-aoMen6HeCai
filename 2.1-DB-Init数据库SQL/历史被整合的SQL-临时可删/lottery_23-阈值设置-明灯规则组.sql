-- ==============================================================================
-- lottery_23 阈值设置新增「反向明灯」规则组（contrarian.minN）
-- 背景：阈值设置原先只有 遗漏/连势/共识/拐点/复合/回测 六组，明灯（平台评测）判定门槛硬编码 30 条。
--   现把样本门槛暴露为可配置规则：conf_insight_rule_sys 增加 contrarian.minN（默认 30）。
-- 幂等：不存在才插入；重复执行安全。
-- 回滚：DELETE FROM conf_insight_rule_sys WHERE rule_key='contrarian.minN';
-- ==============================================================================
SET NAMES utf8mb4;
USE lottery;

INSERT INTO conf_insight_rule_sys (rule_key, rule_group, category, label, threshold, enabled, sort_order)
SELECT 'contrarian.minN', 'contrarian', NULL, '明灯样本门槛（已结算条数≥该值才下强结论）', 30, 1, 70
  FROM DUAL
 WHERE NOT EXISTS (SELECT 1 FROM conf_insight_rule_sys WHERE rule_key = 'contrarian.minN');

-- 验证
SELECT rule_key, rule_group, label, threshold, enabled FROM conf_insight_rule_sys WHERE rule_group = 'contrarian';