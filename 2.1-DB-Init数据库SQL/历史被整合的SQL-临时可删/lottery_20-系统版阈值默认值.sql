-- lottery_20 系统版阈值默认值快照
-- 用途：阈值设置弹窗「存为默认值」→ 保存当前配置快照；「恢复默认配置」→ 读取该快照。
-- 单行表（id=1）；表为空时回退代码内置默认值。
-- 幂等：CREATE TABLE IF NOT EXISTS。
SET NAMES utf8mb4;
USE lottery;

CREATE TABLE IF NOT EXISTS `conf_insight_default` (
  `id` TINYINT UNSIGNED NOT NULL DEFAULT 1 COMMENT '固定 1：单份默认配置',
  `payload_json` LONGTEXT NOT NULL COMMENT '规则/灵敏度/档位边界快照',
  `updated_by` BIGINT UNSIGNED NULL COMMENT '最后保存人',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='系统版重点关注：恢复默认配置使用的默认值快照';
