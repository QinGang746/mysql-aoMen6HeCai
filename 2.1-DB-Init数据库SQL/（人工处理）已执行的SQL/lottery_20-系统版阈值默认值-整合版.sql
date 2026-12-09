-- ============================================================
-- lottery_21 系统版阈值默认值（整合版，替代 lottery_20 + lottery_21）
-- 内容：建 conf_insight_default 单行表 + 写入当前默认值快照。
-- 用途：「阈值设置 → 存为默认值 / 恢复默认配置」使用的默认快照。
--       本脚本不改变当前生效阈值；如需生效，执行后在页面点「恢复默认配置 → 保存并重算」。
-- 幂等：CREATE TABLE IF NOT EXISTS；默认快照 ON DUPLICATE KEY UPDATE。
-- 执行：mysql --default-character-set=utf8mb4 -u<user> -p lottery < lottery_21-系统版阈值默认值-整合版.sql
-- ============================================================
SET NAMES utf8mb4;
USE lottery;

CREATE TABLE IF NOT EXISTS `conf_insight_default` (
  `id` TINYINT UNSIGNED NOT NULL DEFAULT 1 COMMENT '固定 1：单份默认配置',
  `payload_json` LONGTEXT NOT NULL COMMENT '规则/灵敏度/档位边界快照',
  `updated_by` BIGINT UNSIGNED NULL COMMENT '最后保存人',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='系统版重点关注：恢复默认配置使用的默认值快照';

INSERT INTO `conf_insight_default` (`id`, `payload_json`, `updated_by`)
VALUES (1, '{"rules":[{"key":"omission.number","threshold":120,"enabled":true},{"key":"omission.zodiac","threshold":30,"enabled":true},{"key":"omission.color","threshold":15,"enabled":true},{"key":"omission.head","threshold":15,"enabled":true},{"key":"omission.tail","threshold":35,"enabled":true},{"key":"omission.wuxing","threshold":15,"enabled":true},{"key":"omission.size","threshold":10,"enabled":true},{"key":"contrarian.minN","threshold":30,"enabled":true},{"key":"omission.parity","threshold":10,"enabled":true},{"key":"streak.hit","threshold":25,"enabled":true},{"key":"streak.miss","threshold":4,"enabled":true},{"key":"consensus.hot","threshold":88,"enabled":true},{"key":"consensus.cold","threshold":70,"enabled":true},{"key":"turning.deviation","threshold":20,"enabled":true},{"key":"turning.deviation.cliff","threshold":45,"enabled":true},{"key":"compound.omission","threshold":100,"enabled":true},{"key":"calendar.position","threshold":15,"enabled":true},{"key":"backtest.stoploss","threshold":20,"enabled":true},{"key":"contrarian.signalsOnly","threshold":1,"enabled":true},{"key":"pattern.zodiac","threshold":300,"enabled":true},{"key":"pattern.number","threshold":999,"enabled":true},{"key":"pattern.summaryZodiac","threshold":40,"enabled":true},{"key":"pattern.summaryNumber","threshold":150,"enabled":true},{"key":"pattern.summaryColor","threshold":10,"enabled":true},{"key":"pattern.summaryWuxing","threshold":15,"enabled":true},{"key":"streak.type.9x","threshold":15,"enabled":true},{"key":"streak.type.9x.miss","threshold":3,"enabled":true},{"key":"streak.type.8x","threshold":18,"enabled":true},{"key":"streak.type.8x.miss","threshold":4,"enabled":true},{"key":"streak.type.7x","threshold":20,"enabled":true},{"key":"streak.type.7x.miss","threshold":5,"enabled":true},{"key":"streak.type.6x","threshold":22,"enabled":true},{"key":"streak.type.6x.miss","threshold":6,"enabled":true},{"key":"streak.type.4x","threshold":25,"enabled":true},{"key":"streak.type.4x.miss","threshold":8,"enabled":true}],"sensitivity":"standard","gradeBounds":{"low":{"watch":90,"high":130},"standard":{"watch":75,"high":110},"high":{"watch":50,"high":100}}}', NULL)
ON DUPLICATE KEY UPDATE
  `payload_json` = VALUES(`payload_json`),
  `updated_by` = NULL,
  `updated_at` = NOW();

-- 验证：应返回 1 行；omission_number=120、compound_omission=100、rules_count=35
SELECT `id`, `updated_at`,
       JSON_LENGTH(JSON_EXTRACT(`payload_json`, '$.rules')) AS rules_count,
       JSON_EXTRACT(`payload_json`, '$.rules[0].threshold') AS omission_number,
       JSON_EXTRACT(`payload_json`, '$.rules[15].threshold') AS compound_omission
  FROM `conf_insight_default` WHERE `id` = 1;
