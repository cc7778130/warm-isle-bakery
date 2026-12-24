# 暖屿烘焙 WARM ISLE

《低代码开发》课程期末作业的项目站点：宠物友好烘焙品牌的响应式交互站点，前端纯静态（单文件 HTML + 原生 JS），数据层接入 **Supabase**，通过 **GitHub** 管理版本、**Vercel** 自动部署。

在线预览：https://warm-isle-bakery.vercel.app （本次部署地址 https://warm-isle-bakery-hyivo1w07-cc7778130.vercel.app ）
代码仓库：https://github.com/cc7778130/warm-isle-bakery
数据库：Supabase 项目 `task-manager`（https://mdxikgbbkhwcoweztipc.supabase.co ，region: ap-southeast-1）

## 一、这是什么

一个包含 7 个视图的移动优先站点：

| 路由 | 页面 | 关键能力 |
|---|---|---|
| `#home` | 首页 | 首屏品牌区、三卖点、热销三宫格、暖屿值引导 |
| `#products` | 产品展示 | 分类筛选、三种排序、售罄置灰 |
| `#product/:id` | 产品详情 | 规格切换、数量步进、加购、同款推荐 |
| `#booking` | 烘焙预约 | 7 天内日期、时段名额实时计算、满员置灰 |
| `#member` | 会员 · 暖屿值 | 会员卡、暖屿值明细、暖屿小铺兑换 |
| `#store` | 门店介绍 | 地址营业信息、门店照片墙 |
| `#admin` | 后台管理 | 商品 / 订单 / 预约 / 会员四张视图 |

站点在未配置 Supabase 时会用内置演示数据（`PRODUCTS` 常量）直接跑通全部交互；
一旦在 `config.js` 里填上项目的 URL 与 anon key，商品会自动改为从数据库读取。

## 二、目录结构

```
warm-isle-bakery/
├─ index.html            # 站点本体（单文件：结构 + 样式 + 交互）
├─ config.js             # Supabase 连接配置（只放 anon key）
├─ assets/               # 图片素材
├─ supabase/
│  ├─ schema.sql         # 建表 + RLS 策略 + 业务函数
│  └─ seed.sql           # 演示数据
└─ README.md
```

## 三、本地跑起来

纯静态，任意静态服务器即可：

```bash
# 方式一：Python
python3 -m http.server 3000

# 方式二：Node
npx serve .
```

浏览器打开 `http://localhost:3000`。
（直接双击 `index.html` 也能看，但部分浏览器对 `file://` 的 localStorage 有限制。）

## 四、连接 Supabase

1. 打开 [supabase.com](https://supabase.com) 新建项目，区域建议选 **Northeast Asia (Tokyo)** 或 **Southeast Asia (Singapore)**，国内访问延迟更低。
2. 进入 **SQL Editor**，先整段执行 `supabase/schema.sql`，再执行 `supabase/seed.sql`。
3. 到 **Project Settings → API** 复制：
   - `Project URL`
   - `anon public` key
4. 填进 `config.js`：

```js
window.WISLE_CONFIG = {
  SUPABASE_URL: "https://xxxx.supabase.co",
  SUPABASE_ANON_KEY: "eyJhbGciOi..."
};
```

5. 刷新页面，浏览器控制台出现「已从 Supabase 读取 6 个商品」即为接通。

> ⚠️ 只填 anon key。`service_role` key 拥有绕过 RLS 的全部权限，一旦写进前端就等于把数据库公开了。

## 五、数据库设计要点

- **7 张表**：`products`、`profiles`、`orders`、`order_items`、`bookings`、`points_ledger`、`redemptions`（另有 `rewards` 存兑换物）。
- **RLS 全开**：用户只能读自己的订单、预约与暖屿值流水；商品仅管理员可写。
- **管理员判定**用 `security definer` 的 `is_admin()`，避免策略递归。
- **三个事务函数**，前端不能绕过：
  - `create_order(items jsonb)`：行锁校验库存 → 扣库存 → 写订单与明细，返回 `INSUFFICIENT_STOCK` / `PRODUCT_OFF_SHELF` 等错误码。
  - `book_session(...)`：按「日期 + 时段」加咨询锁，二次校验 8 人上限，返回 `SLOT_FULL`。
  - `redeem_reward(id)`：校验暖屿值与库存 → 扣减 → 写流水与兑换记录。
  - `complete_order(order_no)`：管理员核销，按实付金额 1:1 发放暖屿值，重复调用不会重复发放。

## 六、部署到 Vercel

```bash
npm i -g vercel
vercel login
vercel --prod
```

或在 [vercel.com/new](https://vercel.com/new) 直接导入本 GitHub 仓库：

- Framework Preset：**Other**
- Build Command：留空
- Output Directory：留空（根目录就是静态站点）
- 环境变量：本项目的 Supabase 配置写在 `config.js` 里，不需要额外环境变量；若改造成 Next.js 再用 `NEXT_PUBLIC_SUPABASE_URL` 等。

## 七、已知限制（如实说明）

- 后台 `/admin` 目前是**静态演示数据**，还没有接真实鉴权与 CRUD；真正的权限在 Supabase RLS 层（`profiles.role = 'admin'`）。
- 登录功能尚未接 `supabase.auth`，`create_order` 等函数需要登录态，接上 Auth 后才可真实下单。
- 商品图片为演示素材，正式使用请换成自己拍摄或授权的图片。

## 八、后续可以做的三件事

1. 接 `supabase.auth` 的邮箱验证码登录，把「点心篮 → 下单」真正跑通。
2. 后台改成读 `orders` / `bookings` 真实数据，核销按钮调 `complete_order`。
3. 商品图迁到 Supabase Storage，`image_url` 存公开地址。
