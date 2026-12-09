
-- 1. 先预览：看哪些行会被改、改完长什么样（建议先跑这个确认）
SELECT prediction_content AS 原内容,
       SUBSTRING_INDEX(prediction_content, '、', 2) AS 清洗后
  FROM prediction_record
 where predict_type ='波色' and  prediction_content LIKE '%、%、%';   
-- 2. 确认无误后执行清洗
UPDATE prediction_record
   SET prediction_content = SUBSTRING_INDEX(prediction_content, '、', 2)
 WHERE prediction_content LIKE '%、%、%';
