-- ============================================================
-- 暖屿烘焙 WARM ISLE · 演示数据
-- 在 schema.sql 执行完之后再跑这一段
-- ============================================================

-- 商品（图片可换成自己在 Supabase Storage 里上传的地址）
insert into public.products (name, category, price, stock, unit, description, image_url, tag, sales, sort_no) values
('猫爪曲奇',        'cookie','18.00', 24, '6 枚 / 袋',  '低糖奶香面团，掌心压出四个小肉垫，烤到边缘微焦。',      null, '本周人气 No.1', 326, 1),
('黄油可颂',        'bread', '22.00', 12, '1 个 / 85g', '32 层折叠，动物黄油，出炉 2 小时内最好吃。',            null, '出炉 08:00',   268, 2),
('小狗吐司',        'bread', '26.00',  8, '半条 / 220g','生吐司配方，加了一点点蜂蜜，撕着吃最软。',            null, '招牌',         214, 3),
('焦糖肉桂卷',      'bread', '20.00',  0, '1 个 / 90g', '肉桂糖霜卷，卷心是融化的焦糖，甜得很有分寸。',        null, '',             156, 4),
('开心果猫爪（罐装）','cookie','38.00', 15, '12 枚 / 罐','一罐 12 枚，可可与奶香双色，适合分享。',              null, '分享装',       132, 5),
('暖屿曲奇礼盒',    'gift',  '68.00',  6, '24 枚 / 盒', '四格分装，附手写卡片，送礼不会出错。',                null, '礼盒',          88, 6);

-- 暖屿小铺
insert into public.rewards (name, cost, stock) values
('猫爪贴纸一套', 100, 99),
('黄油可颂一只', 300,  5),
('暖屿帆布袋',   800,  3);

-- 如果没有开启邮箱确认，可直接在 Auth 面板手动建一个演示账号，
-- 建好后把该账号提升为管理员：
-- update public.profiles set role = 'admin', nickname = '店主', points = 1280 where nickname = 'admin';

-- 示例预约（今天两个时段，方便看名额占用效果）
insert into public.bookings (booking_no, name, phone, book_date, timeslot, course, people, status) values
('B0001','演示用户A','13800000001', current_date, '14:00', '猫爪曲奇课', 3, 'confirmed'),
('B0002','演示用户B','13800000002', current_date, '14:00', '小狗吐司课', 3, 'confirmed'),
('B0003','演示用户C','13800000003', current_date, '10:00', '亲子烘焙课', 2, 'confirmed');
