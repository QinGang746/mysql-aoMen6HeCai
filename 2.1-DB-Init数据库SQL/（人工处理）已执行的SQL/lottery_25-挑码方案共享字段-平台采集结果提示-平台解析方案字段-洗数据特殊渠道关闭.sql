-- lottery_26：挑码方案收藏支持共享
-- 0/缺省 = 仅自己可见；1 = 共享给所有拥有「挑码工具」权限的用户查看/合并（仅创建者可取消共享和删除）。

ALTER TABLE conf_pick_scheme
  ADD COLUMN is_shared TINYINT(1) NOT NULL DEFAULT 0 COMMENT '是否共享给其他用户：0私有 1共享' AFTER any_count;

-- lottery_27：数据源列表展示最近一次试采/采集结果
-- 成功时保存期号+内容，失败时保存错误原因；仅展示用，不参与业务计算。

ALTER TABLE platform_info
  ADD COLUMN fetch_message VARCHAR(255) NULL COMMENT '最近一次采集/试采结果：成功期号+内容或失败原因' AFTER fetch_tag;


-- lottery_28：栏目级解析方案（有序列表）
-- 空/NULL 视为 ["auto"]；多个方案按数组顺序尝试，第一个解析成功即采用。
ALTER TABLE platform_info
  ADD COLUMN parse_modes JSON NULL COMMENT '解析方案有序列表，如 ["auto"]；空=auto' AFTER api_content_label;


-- lottery_29：关闭不支持的“三个半单双 / 合数大小”栏目，并标记解析方案 skip
-- 441/446/456/458：内容为 小单大双小双 等三组半单双组合，不属于大小类型
-- 454：合数大小（合大/合小），不是大/小语义
UPDATE platform_info
   SET api_enabled = 0,
       fetch_tag = '不支持采集',
       fetch_message = '不采集：三个半单双组合，不属于大小类型',
       parse_modes = JSON_ARRAY('skip')
 WHERE plat_name ='17图库' and plat_predict_name in ("敷衍莲花","防晒雷鸣","喜欢青春","喜欢晚餐") ;

UPDATE platform_info
   SET api_enabled = 0,
       fetch_tag = '不支持采集',
       fetch_message = '不采集：合数大小（合大/合小）不是大/小语义',
       parse_modes = JSON_ARRAY('skip')
 WHERE plat_name ='17图库' and plat_predict_name in ("广博豹猫") ;

