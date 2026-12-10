module.exports =
  pkg:
    name: 'gantt', version: '0.0.1'
    # lite: 不帶 d3 的 base. 補間走 chart.anim, 可以逐格錄影 ( 見 @plotdb/chart utils/anim )
    extend: {name: "@makechart/base", version: "^0.2.2", path: "lite/index.html"}
    dependencies: []
    i18n:
      "zh-TW":
        # dimension
        "name": "名稱"
        "start": "開始"
        "end": "結束"
        "category": "分類"
        "progress": "進度"
        # 圖上的字
        "today": "今天"
        # config: 區塊
        "time": "時間"
        "axis": "時間軸"
        "grid": "格線"
        "sort": "排序"
        "row": "列"
        "group": "分組"
        "bar": "長條"
        "milestone": "里程碑"
        "label": "標籤"
        "weekend": "週末"
        # config: 項目
        "inclusiveEnd": "結束日算在內"
        "weekStart": "每週的第一天"
        "dateFormat": "日期格式"
        "position": "位置"
        "context": "上層時間"
        "format": "格式"
        "font": "字型"
        "show": "顯示"
        "color": "顏色"
        "opacity": "不透明度"
        "dash": "虛線長度"
        "field": "依據"
        "dir": "方向"
        "names": "顯示名稱欄"
        "maxLabelWidth": "名稱最大寬度 (%)"
        "padding": "列間距"
        "maxHeight": "列的最大高度 (px)"
        "stripe": "斑馬紋"
        "enabled": "啟用"
        "summary": "分組總覽條"
        "style": "樣式"
        "radius": "圓角"
        "size": "大小"
        "content": "內容"
        "date": "日期"
        "text": "文字"
        # config: 選項
        "top": "上方"
        "bottom": "下方"
        "monday": "星期一"
        "sunday": "星期日"
        "none": "原順序"
        "duration": "時間長度"
        "asc": "升冪"
        "desc": "降冪"
        "fill": "填滿"
        "outline": "外框"
        "overlay": "細條疊加"
        "auto": "自動"
        "dates": "起訖日期"
        "inside": "內側"
        "outside": "外側"
  init: ({root, context, t, pubsub}) ->
    pubsub.fire \init, mod: mod {context, tr: t}

svgns = "http://www.w3.org/2000/svg"
HOUR = 36e5
DAY = 864e5
# 各單位的約略長度, 只拿來挑刻度間距
UNIT = minute: 6e4, hour: HOUR, day: DAY, week: 7 * DAY, month: 30.436875 * DAY, year: 365.2425 * DAY
# 沒指定 palette 時的配色: 第一色是藍, 單色的甘特圖才不會整片紅色像警示
default-colors = <[#3f7fd8 #2fb5a4 #f2a541 #8e6cd8 #e5677a #6aa84f #5b6b7f]>
# 標籤與長條之間的距離 ( px )
GAP = 4

num = (v) -> if typeof(v) == \number and isFinite(v) => v else null
clamp = (v, a, b) -> if v < a => a else if v > b => b else v
# konfig 把 false / 0 的預設值丟掉 ( 見 @plotdb/chart 的 default-config ), 沒設定時要自己補
on-off = (v, def) -> if v? => !!v else def
# konfig 的 color widget 會用 ldcolor.web 轉預設值, `auto` 會變成 `transparent`, 兩者都算自動
is-auto = (c) -> !c or c in <[auto transparent]>

# 依語言取字串, 比對順序同 @plotdb/chart: 完整碼 -> `-` 前段 -> zh* 對 zh-TW / zh-CN -> en
i18n = (t, lng) ->
  if typeof(t) != \object => return t
  l = "#{lng or ''}"
  for k in [l, l.split('-').0, (if /^zh/i.test(l) => (if /cn|sg|hans/i.test(l) => \zh-CN else \zh-TW) else '')]
    if k and t[k]? => return t[k]
  t.en

# ---------------------------------------------------------------- 時間
#
# 一律用 UTC 算: 資料裡的日期是「牆上的時間」, 不該因為看的人在哪個時區就差一天.
# 帶時區的 ISO 字串 ( Z / +08:00 ) 會先換成 UTC 的那一刻.

# Date.UTC 會把 0 ~ 99 年當成 1900 年代, 西元前也要能表示, 所以年份另外設
mkdate = (y, m = 0, d = 1, h = 0, mi = 0, s = 0) ->
  t = new Date 0
  t.setUTCFullYear y, m, d
  t.setUTCHours h, mi, s, 0
  t.getTime!

from-number = (n) ->
  if !isFinite(n) => return null
  # 四位數以內的整數是年份 ( 可以是負的, 代表西元前 )
  if Number.isInteger(n) and Math.abs(n) < 10000 => return {t: mkdate(n), prec: \year}
  # 試算表的日期序號 ( 1900 系統 ): 20000 ~ 80000 約是 1954 ~ 2119 年. 小數部分是一天中的時間
  if n >= 20000 and n < 80000 => return {t: Math.round((n - 25569) * DAY), prec: (if n % 1 => \time else \day)}
  # epoch 毫秒
  if Math.abs(n) >= 1e11 => return {t: n, prec: \time}
  null

# 回傳 {t, prec}: t 是毫秒, prec 是資料寫到多細 ( year / month / day / time ), 決定結束日要不要算在內與預設的日期格式
parse-time = (v) ->
  if !(v?) => return null
  if v instanceof Date => return (if isNaN(v.getTime!) => null else {t: v.getTime!, prec: \time})
  if typeof(v) == \number => return from-number v
  s = "#v".trim!
  if !s => return null
  if /^-?\d+(\.\d+)?$/.test(s) => return from-number +s
  # 中文寫法: 2026年1月5日 -> 2026-1-5
  s = s.replace(/\s*年\s*/, '-').replace(/\s*月\s*/, '-').replace(/\s*[日號号]\s*/, ' ').trim!.replace(/-$/, '')
  m = /^(-?\d{1,6})(?:[-\/.](\d{1,2})(?:[-\/.](\d{1,2}))?)?(?:(?:T|\s+)(\d{1,2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?)?\s*(Z|[+-]\d{2}:?\d{2})?$/i.exec s
  if m =>
    [y, mo, d, h, mi, sec] = [1 to 6].map -> if m[it]? => +m[it] else null
    # 12/25/2026 這種月 / 日 / 年的寫法會先被當成 12 年 25 月, 交給 Date 處理
    if !((mo? and mo > 12) or (d? and d > 31) or (h? and h > 24)) =>
      t = mkdate y, (if mo? => mo - 1 else 0), (d ? 1), (h ? 0), (mi ? 0), (sec ? 0)
      if m.7 and m.7.toUpperCase! != \Z =>
        z = /([+-])(\d{2}):?(\d{2})/.exec m.7
        t -= (if z.1 == '-' => -1 else 1) * (+z.2 * 60 + +z.3) * 6e4
      prec = if h? => \time else if d? => \day else if mo? => \month else \year
      return {t, prec}
  d = new Date s
  if isNaN(d.getTime!) => return null
  has-time = d.getHours! or d.getMinutes! or d.getSeconds!
  t = mkdate d.getFullYear!, d.getMonth!, d.getDate!, d.getHours!, d.getMinutes!, d.getSeconds!
  {t, prec: (if has-time => \time else \day)}

add-time = (t, unit, n = 1) ->
  d = new Date t
  switch unit
  | \year => d.setUTCFullYear(d.getUTCFullYear! + n)
  | \month => d.setUTCMonth(d.getUTCMonth! + n)
  | otherwise => d.setTime(t + n * (UNIT[unit] or DAY))
  d.getTime!

# 往前取整到刻度. ws: 一週從星期幾開始 ( 0 = 星期日 )
floor-time = (t, unit, step = 1, ws = 1) ->
  d = new Date t
  [y, m, day, h] = [d.getUTCFullYear!, d.getUTCMonth!, d.getUTCDate!, d.getUTCHours!]
  switch unit
  | \year => mkdate(Math.floor(y / step) * step)
  | \month => mkdate(y, Math.floor(m / step) * step)
  | \week => mkdate(y, m, day) - ((d.getUTCDay! - ws + 7) % 7) * DAY
  | \day => mkdate(y, m, day)
  | \hour => mkdate(y, m, day, Math.floor(h / step) * step)
  | otherwise => t

# 刻度間距的候選, 由密到疏. center: 標籤寫在區間中間 ( 一天、一個月 ), 否則寫在刻度上
STEPS = [
  {unit: \hour, step: 1}, {unit: \hour, step: 3}, {unit: \hour, step: 6}, {unit: \hour, step: 12}
  {unit: \day, step: 1, center: true}, {unit: \day, step: 2}
  {unit: \week, step: 1}, {unit: \week, step: 2}
  {unit: \month, step: 1, center: true}, {unit: \month, step: 3, center: true}, {unit: \month, step: 6, center: true}
  {unit: \year, step: 1, center: true}
] ++ [2 5 10 25 50 100 250 500 1000 2500 5000].map -> {unit: \year, step: it}
# 上層 ( 背景脈絡 ) 用的單位
CONTEXT = hour: \day, day: \month, week: \month, month: \year

MONTH = en: <[Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec]>
MONTH-LONG = en: <[January February March April May June July August September October November December]>
WEEKDAY = en: <[Sun Mon Tue Wed Thu Fri Sat]>, zh: <[週日 週一 週二 週三 週四 週五 週六]>
pad2 = (v) -> if v < 10 => "0#v" else "#v"

TOKEN = new RegExp "\\[[^\\]]*\\]|YYYY|YY|MMMM|MMM|MM|M|DD|D|ddd|HH|H|mm|ss|Q", \g
# 日期格式: YYYY YY MMMM MMM MM M DD D ddd HH H mm ss Q, 中括號裡的字照原樣輸出
fmt-date = (t, pattern, lng) ->
  zh = /^zh/i.test(lng or '')
  d = new Date t
  [y, m, day, h, mi, s, wd] = [d.getUTCFullYear!, d.getUTCMonth!, d.getUTCDate!, d.getUTCHours!, d.getUTCMinutes!, d.getUTCSeconds!, d.getUTCDay!]
  pattern.replace TOKEN, (k) ->
    switch k
    | \YYYY => (if y < 0 => (if zh => "前#{-y}" else "#{-y} BC") else "#y")
    | \YY => pad2(((y % 100) + 100) % 100)
    | \MMMM => (if zh => "#{m + 1}月" else MONTH-LONG.en[m])
    | \MMM => (if zh => "#{m + 1}月" else MONTH.en[m])
    | \MM => pad2(m + 1)
    | \M => "#{m + 1}"
    | \DD => pad2 day
    | \D => "#day"
    | \ddd => (if zh => WEEKDAY.zh[wd] else WEEKDAY.en[wd])
    | \HH => pad2 h
    | \H => "#h"
    | \mm => pad2 mi
    | \ss => pad2 s
    | \Q => "Q#{Math.floor(m / 3) + 1}"
    | otherwise => k.slice 1, -1

# 依資料寫到多細決定預設的日期格式
date-pattern = (prec, zh) ->
  switch prec
  | \year => \YYYY
  | \month => (if zh => "YYYY年M月" else "MMM YYYY")
  | \time => "YYYY-MM-DD HH:mm"
  | otherwise => "YYYY-MM-DD"

# 刻度標籤 ( 下層 ). ctx: 上層有沒有顯示 - 有的話年 / 月交給上層, 這裡寫短一點
tick-text = (t, s, ctx, lng) ->
  zh = /^zh/i.test(lng or '')
  f = (p) -> fmt-date t, p, lng
  switch s.unit
  | \hour => (if ctx => f("HH:mm") else f(if zh => "M/D HH:mm" else "MMM D HH:mm"))
  | \day, \week => (if ctx => f(\D) else f(if zh => "M/D" else "MMM D"))
  | \month =>
    m = new Date(t).getUTCMonth!
    txt = if s.step == 3 => "Q#{Math.floor(m / 3) + 1}" else if s.step == 6 => "H#{Math.floor(m / 6) + 1}"
    else f(if zh => "M月" else \MMM)
    if ctx => txt else (if zh => "#{f \YYYY}年 #txt" else "#txt #{f \YYYY}")
  | otherwise => f \YYYY

context-text = (t, unit, lng) ->
  zh = /^zh/i.test(lng or '')
  pat = switch unit
  | \day => (if zh => "M月D日 ddd" else "ddd, MMM D")
  | \month => (if zh => "YYYY年M月" else "MMMM YYYY")
  | otherwise => (if zh => "YYYY年" else \YYYY)
  fmt-date t, pat, lng

# 時間長度. prec 是這一列的精度: 只寫到年就算年, 寫到月就算月, 有時間而且不到兩天就算小時
duration-text = (s, e, prec, lng) ->
  zh = /^zh/i.test(lng or '')
  round = (v) -> +v.toFixed(1)
  unit = (n, en, zh-unit) -> if zh => "#n #zh-unit" else "#n #en#{if n == 1 or en in <[yr mo hr min]> => '' else 's'}"
  if prec == \year => return unit(Math.round((e - s) / UNIT.year), \yr, \年)
  if prec == \month =>
    [a, b] = [new Date(s), new Date(e)]
    return unit((b.getUTCFullYear! - a.getUTCFullYear!) * 12 + b.getUTCMonth! - a.getUTCMonth!, \mo, \個月)
  if prec == \time and e - s < 2 * DAY =>
    if e - s < HOUR => return unit(Math.round((e - s) / 6e4), \min, \分鐘)
    return unit(round((e - s) / HOUR), \hr, \小時)
  unit(round((e - s) / DAY), \day, \天)

PREC = year: 0, month: 1, day: 2, time: 3

# 字太長就從尾巴截掉, 補上刪節號. 以字元 ( 不是 UTF-16 code unit ) 為單位才不會切壞 emoji
ellipsis = (text, max, width) ->
  if width(text) <= max => return text
  cs = Array.from text
  [lo, hi] = [0, cs.length]
  while lo < hi
    m = Math.ceil((lo + hi) / 2)
    if width(cs.slice(0, m).join('').trimEnd! + '…') <= max => lo = m else hi = m - 1
  if lo == 0 => return ''
  cs.slice(0, lo).join('').trimEnd! + '…'

# ---------------------------------------------------------------- 範例
bind = (o) -> Object.fromEntries [[k, {key: v}] for k, v of o]
sample-list =
  * name: \project, label: {en: "Project plan", "zh-TW": "專案時程"}
    raw: (lng) ->
      zh = /^zh/i.test(lng or '')
      [P, D, B] = if zh => <[規劃 設計 開發]> else <[Plan Design Build]>
      rows = [
        [["Kickoff", "啟動會議"], P, "2026-01-05", "", 100]
        [["Requirements", "需求訪談"], P, "2026-01-05", "2026-01-16", 100]
        [["User research", "使用者研究"], P, "2026-01-12", "2026-01-23", 100]
        [["Wireframes", "線框稿"], D, "2026-01-19", "2026-01-30", 100]
        [["Visual design", "視覺設計"], D, "2026-01-26", "2026-02-13", 80]
        [["Design review", "設計審查"], D, "2026-02-16", "", 0]
        [["Frontend", "前端開發"], B, "2026-02-02", "2026-03-13", 55]
        [["Backend", "後端開發"], B, "2026-02-02", "2026-03-06", 70]
        [["Integration", "系統整合"], B, "2026-03-02", "2026-03-20", 20]
        [["QA", "測試"], B, "2026-03-16", "2026-03-31", 0]
        [["Launch", "正式上線"], B, "2026-04-01", "", 0]
      ]
      ks = if zh => <[任務 階段 開始 結束 進度]> else <[task phase start end progress]>
      rows.map (r) -> Object.fromEntries [[ks.0, r.0[if zh => 1 else 0]], [ks.1, r.1], [ks.2, r.2], [ks.3, r.3], [ks.4, r.4]]
    binding: (lng) ->
      ks = if /^zh/i.test(lng or '') => <[任務 階段 開始 結束 進度]> else <[task phase start end progress]>
      bind name: ks.0, category: ks.1, start: ks.2, end: ks.3, progress: ks.4
  # 年的尺度, 有西元前. 結束年就是下一個朝代的開始年, 不算在內
  * name: \history, label: {en: "Chinese dynasties", "zh-TW": "中國朝代"}
    raw: (lng) ->
      zh = /^zh/i.test(lng or '')
      [
        ["Qin", "秦", -221, -206], ["Han", "漢", -206, 220], ["Three Kingdoms", "三國", 220, 280]
        ["Jin", "晉", 266, 420], ["Northern & Southern", "南北朝", 420, 589], ["Sui", "隋", 581, 618]
        ["Tang", "唐", 618, 907], ["Five Dynasties", "五代十國", 907, 979], ["Song", "宋", 960, 1279]
        ["Yuan", "元", 1271, 1368], ["Ming", "明", 1368, 1644], ["Qing", "清", 1644, 1912]
      ].map (r) -> if zh => {朝代: r.1, 開始: r.2, 結束: r.3} else {dynasty: r.0, start: r.2, end: r.3}
    binding: (lng) ->
      if /^zh/i.test(lng or '') => bind name: \朝代, start: \開始, end: \結束
      else bind name: \dynasty, start: \start, end: \end
    cfg: -> time: {inclusive-end: false}
  # 小時的尺度: 兩天的研討會
  * name: \schedule, label: {en: "Conference schedule", "zh-TW": "研討會議程"}
    raw: (lng) ->
      zh = /^zh/i.test(lng or '')
      [T, W, S] = if zh => <[演講 工作坊 交流]> else <[Talk Workshop Social]>
      rows = [
        [["Registration", "報到"], S, "2026-05-12 08:30", "2026-05-12 09:30"]
        [["Opening keynote", "開幕演講"], T, "2026-05-12 09:30", "2026-05-12 10:30"]
        [["Workshop A", "工作坊 A"], W, "2026-05-12 11:00", "2026-05-12 13:00"]
        [["Panel", "座談"], T, "2026-05-12 14:00", "2026-05-12 15:30"]
        [["Workshop B", "工作坊 B"], W, "2026-05-12 15:45", "2026-05-12 17:45"]
        [["Reception", "晚宴"], S, "2026-05-12 18:30", "2026-05-12 21:00"]
        [["Day 2 keynote", "第二天主題演講"], T, "2026-05-13 09:00", "2026-05-13 10:00"]
        [["Hackathon", "黑客松"], W, "2026-05-13 10:00", "2026-05-13 16:00"]
        [["Awards", "頒獎"], T, "2026-05-13 16:30", ""]
      ]
      ks = if zh => <[議程 類型 開始 結束]> else <[session type start end]>
      rows.map (r) -> Object.fromEntries [[ks.0, r.0[if zh => 1 else 0]], [ks.1, r.1], [ks.2, r.2], [ks.3, r.3]]
    binding: (lng) ->
      ks = if /^zh/i.test(lng or '') => <[議程 類型 開始 結束]> else <[session type start end]>
      bind name: ks.0, category: ks.1, start: ks.2, end: ks.3

# 翻譯函式叫 tr: 裡面很多地方用 t 當時間變數, LiveScript 的賦值會改到外層同名的變數
mod = ({context, tr}) ->
  {chart, ldcolor} = context
  {anim: {join}} = chart.utils
  # 字色要跟底色有對比: 亮的底配深字, 暗的底配白字
  ink-on = (c) ->
    try
      {r, g, b} = ldcolor.rgb c
      if (0.299 * r + 0.587 * g + 0.114 * b) > 160 => \#1d2329 else \#fff
    catch e
      \#fff
  # 跟 chart._lng 同一套: i18n module -> <html lang> -> en. 只看 <html lang> 的話,
  # 頁面語言由 i18n module 決定 ( 例如 ?lng=zh-TW ) 時, 範例是中文但刻度會變英文
  lng = ->
    i = if block? and block.i18n and block.i18n.module => block.i18n.module else null
    (if i => (i.language or i.lng) else null) or
      (if document? => document.documentElement.lang else '') or \en

  # ---------------------------------------------------------------- 量字
  # 量字用的探針. 掛在文字自己的 group 裡, 字型才會跟實際畫出來的一樣
  metric = (group, weight) ->
    probe = document.createElementNS svgns, \text
    if weight => probe.setAttribute \font-weight, weight
    group.appendChild probe
    memo = new Map!
    {
      h: parseFloat(getComputedStyle(group).fontSize) or 12
      w: (s) ->
        if !memo.has(s) =>
          probe.textContent = s
          memo.set s, probe.getComputedTextLength!
        memo.get s
      done: -> if probe.parentNode => probe.parentNode.removeChild probe
    }

  # 字級: 繪圖區的字級乘上比例, 再套 config 指定的大小 ( em 以這個為基準 )
  set-font = (c, group, font = {}, ratio = 1, cls) ->
    base = (parseFloat(getComputedStyle(c.layout.get-node \view).fontSize) or 14) * ratio
    m = /^\s*([\d.]+)\s*(em|px)?/.exec("#{font.size or ''}")
    size = if !m => base else if m.2 == \px => +m.1 else base * +m.1
    group.style.fontSize = "#{size}px"
    group.setAttribute \class, "#{cls or ''} #{(font.family or {}).className or ''}".trim!
    size

  samples: (o = {}) -> sample-list.map -> {name: it.name, label: i18n(it.label, o.lng)}
  # 範例資料 ( 說明卡與樣式縮圖用第 0 組 ). o 可能沒傳 ( 舊 host ); 不可用 this ( 呼叫時可能是 mod 或 chart )
  sample: (o = {}) ->
    s = sample-list[o.idx] or sample-list.0
    ret = {raw: s.raw(o.lng), binding: s.binding(o.lng)}
    if s.cfg => ret.cfg = s.cfg(o.lng)
    ret
  # 樣式預設集: 網站先把設定重設成預設值, 再深度合併 config. 所以只寫跟預設不同的部分, 不放資料相關的設定
  styles:
    * id: \default, name: {en: "Default", "zh-TW": "預設"}, config: {}
    # 名字直接寫在長條旁, 拿掉左邊的名稱欄與格線, 長條是膠囊形
    * id: \timeline, name: {en: "Timeline", "zh-TW": "時間軸"}
      config:
        row: {names: false, padding: 0.45}
        bar: {radius: 1}
        label: {content: \name}
        grid: {show: false}
        axis: {position: \bottom}
    # 依分類分組, 每組有標題列與總覽條
    * id: \grouped, name: {en: "Grouped", "zh-TW": "分組"}
      config:
        group: {enabled: true}
        row: {stripe: true}
        label: {content: \progress}
    # 傳統專案管理軟體的樣子: 方角、緊密、斑馬紋、週末底色、名字寫在長條裡
    * id: \classic, name: {en: "Classic", "zh-TW": "經典表格"}
      config:
        row: {padding: 0.2, stripe: true}
        bar: {radius: 0}
        weekend: {show: true}
        label: {content: \dates}
    # 外框長條, 進度是實心的部分
    * id: \outline, name: {en: "Outline", "zh-TW": "外框"}
      config:
        bar: {style: \outline, radius: 0.5}
        row: {padding: 0.4}
    * id: \minimal, name: {en: "Minimal", "zh-TW": "極簡"}
      config:
        row: {padding: 0.6}
        bar: {radius: 1}
        axis: {context: false}
        grid: {show: false}
        label: {show: false}
        progress: {show: false}
  config: do ->
    c = chart.utils.config.from {preset: \default, legend: \legend, tip: \tip}
    font = -> JSON.parse(JSON.stringify chart.utils.config.preset.font)
    auto = (def = \auto) -> {
      type: \color, default: def, presets: <[auto]>
      i18n: {en: {auto: "Auto"}, "zh-TW": {auto: "自動"}}
    }
    # 圖例的項目是分類, 不是資料點: 不對外發 filter, 也沒有數值可排序
    delete c.legend.crossfilter
    c.legend.sort.mode.default = \none
    # 只有幾個分類, 全選 / 全不選兩顆按鈕佔的位置比項目還多
    c.legend.actions.default = false
    c.palette = {} <<< c.palette <<< default: {name: \gantt, colors: default-colors}
    c <<<
      time:
        inclusive-end: type: \boolean, default: true, desc: {en: "count the end date as part of the task, e.g. Jan 5 to Jan 9 is 5 days; only for ends written without a time", "zh-TW": "結束日算在任務之內，例如 1/5 到 1/9 是 5 天；只對沒有寫時間的結束日有效"}
        week-start: type: \choice, values: <[monday sunday]>, default: \monday, desc: {en: "first day of the week, for week ticks", "zh-TW": "每週的第一天，用於以週為單位的刻度"}
        date-format: type: \text, default: '', desc: {en: "date format in labels and the tooltip, e.g. YYYY-MM-DD, MMM D, M/D HH:mm; empty picks one from how the data is written", "zh-TW": "標籤與提示框裡的日期格式，例如 YYYY-MM-DD、MMM D、M/D HH:mm；空白時依資料的寫法自動決定"}
      axis:
        position: type: \choice, values: <[top bottom]>, default: \top, desc: {en: "put the time axis above or below the rows", "zh-TW": "時間軸放在各列的上方或下方"}
        context: type: \boolean, default: true, desc: {en: "add a second row of larger units, e.g. the month above the days, the year above the months", "zh-TW": "多加一層較大的單位，例如日期上方標月份、月份上方標年份"}
        format: type: \text, default: '', desc: {en: "format of the tick labels, e.g. MMM D or YYYY-MM; empty picks one from the time span", "zh-TW": "刻度標籤的格式，例如 MMM D 或 YYYY-MM；空白時依時間跨度自動決定"}
        font: font!
      grid:
        show: type: \boolean, default: true, desc: {en: "draw vertical lines at the time ticks", "zh-TW": "在時間刻度畫垂直格線"}
        color: type: \color, default: \currentColor, desc: {en: "color of the grid lines", "zh-TW": "格線的顏色"}
        opacity: type: \number, default: 0.12, min: 0, max: 1, step: 0.01, desc: {en: "opacity of the grid lines ( 0 to 1 )", "zh-TW": "格線的不透明度 ( 0 到 1 )"}
        dash: type: \number, default: 0, min: 0, max: 20, step: 1, desc: {en: "dash length of the grid lines; 0 draws solid lines ( px )", "zh-TW": "格線的虛線長度；0 表示實線 ( px )"}
      sort:
        field: type: \choice, values: <[none start end name duration]>, default: \none, desc: {en: "what to sort the tasks by: start or end time, name, duration, or none for the data order", "zh-TW": "任務依什麼排序：start 開始時間、end 結束時間、name 名稱、duration 時間長度，none 照資料原本的順序"}
        dir: type: \choice, values: <[asc desc]>, default: \asc, desc: {en: "sort direction: asc puts the earliest or smallest first", "zh-TW": "排序方向：asc 由早到晚、由小到大"}
      row:
        names: type: \boolean, default: true, desc: {en: "show the task names in a column on the left", "zh-TW": "在左側用一欄顯示任務名稱"}
        max-label-width: type: \number, default: 30, min: 5, max: 60, step: 1, desc: {en: "widest the name column may be before names are cut off with an ellipsis, as a percent of the chart width ( % )", "zh-TW": "名稱欄的最大寬度，超過的名稱以刪節號截斷，以圖表寬度的百分比表示 ( % )"}
        padding: type: \number, default: 0.3, min: 0, max: 0.9, step: 0.05, desc: {en: "space between bars, as a fraction of each row's height ( 0 to 0.9 )", "zh-TW": "長條之間的間距，以每列高度的比例表示 ( 0 到 0.9 )"}
        max-height: type: \number, default: 40, min: 10, max: 200, step: 1, desc: {en: "tallest a row may be when there are few tasks ( px )", "zh-TW": "任務少的時候，每列最多多高 ( px )"}
        stripe: type: \boolean, default: false, desc: {en: "shade every other row", "zh-TW": "每隔一列加上淺色底"}
        font: font!
      group:
        enabled: type: \boolean, default: false, desc: {en: "group the tasks by category, each group under a title row; needs the category field bound", "zh-TW": "依分類把任務分組，每組上方有一列標題；需要綁定分類欄位"}
        summary: type: \boolean, default: true, desc: {en: "draw a thin bar on each title row spanning the whole group", "zh-TW": "在每組的標題列畫一條細長條，涵蓋整組的時間"}
      bar:
        style: type: \choice, values: <[fill outline]>, default: \fill, desc: {en: "fill draws solid bars, outline draws an outline with a light fill", "zh-TW": "fill 畫實心長條，outline 畫外框加淺色底"}
        color: auto! <<< {desc: {en: "color of the bars; auto colors them by category with the palette", "zh-TW": "長條的顏色；自動時依分類使用配色"}}
        radius: type: \number, default: 0.25, min: 0, max: 1, step: 0.05, desc: {en: "roundness of the bar corners ( 0 to 1 ); 1 makes pill shapes", "zh-TW": "長條的圓角程度 ( 0 到 1 )；1 為膠囊形"}
        opacity: type: \number, default: 1, min: 0, max: 1, step: 0.05, desc: {en: "opacity of the bars ( 0 to 1 )", "zh-TW": "長條的不透明度 ( 0 到 1 )"}
      progress:
        show: type: \boolean, default: true, desc: {en: "show how much of each task is done; needs the progress field bound", "zh-TW": "顯示每個任務完成了多少；需要綁定進度欄位"}
        style: type: \choice, values: <[fill overlay]>, default: \fill, desc: {en: "fill draws the done part solid and the rest lighter, overlay draws a thin darker bar inside", "zh-TW": "fill 已完成的部分實心、其餘變淡，overlay 在長條裡疊一條較深的細條"}
      milestone:
        size: type: \number, default: 1, min: 0.3, max: 2, step: 0.05, desc: {en: "size of the diamonds for tasks without an end, relative to the bar height", "zh-TW": "沒有結束時間的任務 ( 里程碑 ) 畫成菱形，這是它相對於長條高度的大小"}
        color: auto! <<< {desc: {en: "color of the diamonds; auto uses the color of the task", "zh-TW": "菱形的顏色；自動時使用任務的顏色"}}
      label:
        show: type: \boolean, default: true, desc: {en: "write a label on or next to each bar", "zh-TW": "在每個長條上或旁邊寫標籤"}
        content: type: \choice, values: <[auto name duration dates progress]>, default: \auto, desc: {en: "what the label says: auto shows the progress when there is one and the duration otherwise; or name, duration, dates ( start to end ), progress", "zh-TW": "標籤的內容：auto 有進度時寫進度，沒有時寫時間長度；或 name 名稱、duration 時間長度、dates 起訖日期、progress 進度"}
        position: type: \choice, values: <[auto inside outside]>, default: \auto, desc: {en: "auto writes inside the bar when it fits and outside otherwise; inside hides labels that don't fit; outside always writes next to the bar", "zh-TW": "auto 放得下就寫在長條裡，否則寫在旁邊；inside 放不下就不寫；outside 一律寫在長條旁"}
        color: auto! <<< {desc: {en: "color of the labels; auto picks white or dark for the bar color inside, and the text color outside", "zh-TW": "標籤的顏色；自動時在長條裡依底色選白或深色，長條外用文字顏色"}}
        font: font!
      today:
        show: type: \boolean, default: false, desc: {en: "draw a line at today, or at the date below", "zh-TW": "在今天，或下面指定的日期畫一條線"}
        date: type: \text, default: '', desc: {en: "date of the line, e.g. 2026-03-01; empty uses today", "zh-TW": "線的日期，例如 2026-03-01；空白時用今天"}
        color: type: \color, default: \#e5534b, desc: {en: "color of the line and its tag", "zh-TW": "線與標示的顏色"}
        text: type: \text, default: '', desc: {en: "text of the tag on the line; empty uses Today", "zh-TW": "線上標示的文字；空白時用「今天」"}
      weekend:
        show: type: \boolean, default: false, desc: {en: "shade Saturdays and Sundays when the ticks are days or hours", "zh-TW": "刻度以日或小時為單位時，把週六週日加上底色"}
        color: type: \color, default: \currentColor, desc: {en: "color of the weekend shading", "zh-TW": "週末底色的顏色"}
        opacity: type: \number, default: 0.05, min: 0, max: 1, step: 0.01, desc: {en: "opacity of the weekend shading ( 0 to 1 )", "zh-TW": "週末底色的不透明度 ( 0 到 1 )"}
    c

  # 段落 ( tab ) 的說明, key 是段落的路徑. preset 的段落由 chart.utils.config.tabinfo 掛上來, 共用的 common 與各處的 font 段落由核心補
  tabinfo: chart.utils.config.tabinfo({legend: \legend, tip: \tip}) <<<
    legend: desc: {en: "the categories and their colors; click items to show or hide them", "zh-TW": "各分類與它們的顏色；點項目可以顯示或隱藏"}
    time: desc: {en: "how dates are read and written", "zh-TW": "日期怎麼解讀與顯示"}
    axis: desc: {en: "the time axis: position, the second row of larger units, and label format", "zh-TW": "時間軸：位置、上層較大的單位，以及標籤格式"}
    grid: desc: {en: "vertical lines at the time ticks", "zh-TW": "時間刻度的垂直格線"}
    sort: desc: {en: "the order of the tasks", "zh-TW": "任務的排列順序"}
    row: desc: {en: "the name column, spacing between rows, and shading every other row", "zh-TW": "名稱欄、列與列的間距，以及隔列加底色"}
    group: desc: {en: "grouping the tasks by category", "zh-TW": "依分類把任務分組"}
    bar: desc: {en: "look of the task bars", "zh-TW": "任務長條的外觀"}
    progress: desc: {en: "how much of each task is done", "zh-TW": "每個任務完成了多少"}
    milestone: desc: {en: "tasks without an end, drawn as diamonds", "zh-TW": "沒有結束時間的任務，畫成菱形"}
    label: desc: {en: "the text written on or next to each bar", "zh-TW": "寫在長條上或旁邊的文字"}
    today: desc: {en: "a line marking today or another date", "zh-TW": "標出今天或其他日期的線"}
    weekend: desc: {en: "shading on weekends", "zh-TW": "週末的底色"}
  dimension:
    name: {type: \NCO, name: "name", priority: 10}
    # 有 N 才不會被核心當成數字解析掉 ( 2026-01-05 會變成 2026 ); 日期由 parse 自己讀
    start: {type: \TONR, name: "start", priority: 20}
    end: {type: \TONR, name: "end", priority: 30, optional: true}
    category: {type: \C, name: "category", priority: 40, optional: true}
    progress: {type: \R, name: "progress", priority: 50, optional: true}

  init: ->
    self = @
    @tint = new chart.utils.tint!
    @g = view: @layout.get-group \view
    mk = (tag, cls) ~>
      n = document.createElementNS svgns, tag
      if cls => n.setAttribute \class, cls
      @g.view.appendChild n
    # 由下往上疊
    @g <<<
      defs: mk \defs
      stripe: mk \g, \stripes
      weekend: mk \g, \weekends
      grid: mk \g, \grid
      axis: mk \g, \axis
      names: mk \g, \names
      summary: mk \g, \summaries
      rows: mk \g, \rows
      label: mk \g, \labels
      today: mk \g, \today
    # clipPath 的 id 要在整頁唯一
    @uid = "gantt-#{Math.random!toString(36).substring(2)}"
    @legend = new chart.utils.legend do
      layout: @layout
      name: \legend
      root: @root
      shape: (d) -> @setAttribute \fill, (self.color-of[d.key] or \#ccc)
    @legend.on \select, ~> @resize!; @render!

    node = document.createElement \div
    node.innerHTML = """
    <div ld="group" style="font-size:.75em;opacity:.8"></div>
    <div ld="name" style="font-weight:bold"></div>
    <div ld="value" style="font-size:.9em;white-space:nowrap"></div>
    <div ld="value-alt" style="font-size:.85em;opacity:.8"></div>
    """
    node.style <<<
      padding: '.4em .6em'
      background: \#13171a
      color: \#fff
      borderRadius: \3px
      boxShadow: '0 2px 4px rgba(0,0,0,.3)'
      lineHeight: \1.3em
      fontSize: \.85em
      maxWidth: \20em
    @root.appendChild node
    @tip = new chart.utils.tip {
      root: @root
      node: node
      accessor: ({evt}) ~>
        d = evt.target and evt.target.__data__
        if !(d and d.task) => return null
        item = d.task
        return {
          group: item.cat or ''
          name: item.name
          value: @local.dates-text item
          value-alt: [
            (if item.milestone => tr(\milestone) else duration-text(item.start, item.end, item.prec, lng!))
            (if item.progress? => "#{Math.round(item.progress * 100)}%" else '')
          ].filter(-> it).join ' · '
        }
      range: ~> @layout.get-node \view .getBoundingClientRect!
    }

  destroy: ->
    if @tip => @tip.destroy!
    if @legend => @legend.destroy!

  # 點長條就以任務名稱篩選 ( 跟 pie 點 wedge 一樣走 chart.filter ), 所以 host 收到的是同一種 filter 事件.
  # chart.filter 已經幫我們 parse / bind / resize / render, 這裡只要宣告會發就好
  filter: (filters, internal) ->
  interactions: -> {click: <[name]>}

  parse: ->
    seen = new Map!
    has-name = !!@binding.name
    pkey = (@binding.progress or {}).key
    @tasks = []
    # 寫成 45% 的進度核心解析不出數字, 從原始資料再讀一次
    prog = (d) ->
      v = d.progress
      if num(v)? => return {v, pct: false}
      r = if pkey and d._raw => d._raw[pkey] else null
      if !(r?) or "#r".trim! == '' => return null
      v = parseFloat "#r"
      if isNaN(v) => null else {v, pct: /%/.test("#r")}
    @data.map (d, i) ~>
      s = parse-time d.start
      e = parse-time d.end
      if !s and !e => return
      # 只有結束時間的也當成里程碑
      if !s => [s, e] = [e, null]
      name = if !has-name => "#{i + 1}" else if d.name? => "#{d.name}".trim! else ''
      cat = if d.category? and "#{d.category}".trim! != '' => "#{d.category}".trim! else null
      # join 的 key: 同名的列補序號, 換資料時才對得上
      n = (seen.get(name) or 0) + 1
      seen.set name, n
      key = if n > 1 => "#name\u0000#n" else name
      @tasks.push {key, name, cat, s, e, idx: i, p: prog(d), _raw: d._raw}
    # 進度: 有任何一筆大於 1 ( 或寫了 % ) 就當成百分比
    pct = @tasks.some -> it.p and (it.p.pct or it.p.v > 1)
    @tasks.map (k) -> k.progress = if !k.p => null else clamp((if pct => k.p.v / 100 else k.p.v), 0, 1)
    @cats = Array.from(new Set(@tasks.map(-> it.cat).filter(-> it?)))
    # 顏色依資料順序分配 ( 換資料時重來, palette 的 tag 保留 )
    @tint.reset!

  resize: ->
    cfg = @cfg
    zh = /^zh/i.test lng!
    @root.querySelector('.pdl-layout').classList.toggle \legend-bottom, cfg.legend.position == \bottom
    @tip.toggle(if cfg.tip.enabled? => cfg.tip.enabled else true)
    @tint.set(cfg.palette or {colors: default-colors})

    # ---- 顏色與圖例
    by-cat = is-auto(cfg.bar.color) and @cats.length > 0
    @color-of = {}
    if by-cat => @cats.map (c) ~> @color-of[c] = @tint.get c
    single = if is-auto(cfg.bar.color) => @tint.get(\__single) else cfg.bar.color
    @legend.config({} <<< cfg.legend <<< {crossfilter: false, actions: on-off(cfg.legend.actions, false)})
    @legend.data(if by-cat => @cats.map(-> {key: it, text: it, value: 0}) else [])
    @layout.update false

    # ---- 結束時間 ( 結束日算不算在內會隨設定變 ) 與排序
    inc = on-off cfg.time.inclusive-end, true
    vis = (c) ~> !by-cat or !c? or @legend.is-visible c
    sel = (c) ~> !by-cat or !c? or @legend.is-selected c
    items = @tasks.filter(-> vis it.cat).map (k) ~>
      milestone = !k.e or k.e.t == k.s.t
      start = k.s.t
      end = if milestone => start
      else if inc and k.e.prec != \time => add-time(k.e.t, (if k.e.prec == \day => \day else k.e.prec), 1)
      else k.e.t
      if end < start => [start, end] = [end, start]
      prec = Object.keys(PREC).find(-> PREC[it] == Math.max(PREC[k.s.prec], (if k.e => PREC[k.e.prec] else 0)))
      {} <<< k <<< {start, end, milestone, prec, color: (if by-cat and k.cat? => @color-of[k.cat] else single), dim: !sel(k.cat)}
    key = switch cfg.sort.field
    | \start => (.start)
    | \end => (.end)
    | \name => (.name)
    | \duration => (-> it.end - it.start)
    | otherwise => null
    if key =>
      dir = if cfg.sort.dir == \desc => -1 else 1
      items.sort (a, b) ->
        [va, vb] = [key(a), key(b)]
        (dir * (if va > vb => 1 else if va < vb => -1 else 0)) or (a.idx - b.idx)

    # ---- 列 ( slot ): 分組時每組前面多一列標題
    @grouped = on-off(cfg.group.enabled, false) and @cats.length > 0
    slots = []
    if @grouped =>
      groups = []
      gmap = {}
      items.map (it) ->
        k = if it.cat? => it.cat else ''
        if !gmap[k] => groups.push(gmap[k] = {cat: it.cat, items: []})
        gmap[k].items.push it
      groups.map (g) ~>
        if g.cat? =>
          es = g.items.map (.end)
          ss = g.items.map (.start)
          slots.push {type: \header, key: "\u0001#{g.cat}", cat: g.cat, start: Math.min.apply(Math, ss), end: Math.max.apply(Math, es), color: (if by-cat => @color-of[g.cat] else single)}
        g.items.map -> slots.push {type: \task, key: it.key, item: it, indent: g.cat?}
    else items.map -> slots.push {type: \task, key: it.key, item: it}
    slots.map (s, i) -> s.pos = i
    @items = items
    @slots = slots

    # ---- 版面
    box = @layout.get-box \view
    [W, H] = [box.width, box.height]
    fs-name = set-font @, @g.names, cfg.row.font, 0.85, \names
    fs-axis = set-font @, @g.axis, cfg.axis.font, 0.75, \axis
    fs-label = set-font @, @g.label, cfg.label.font, 0.75, \labels
    # 軸高: 兩層時各一行字
    tier-h = fs-axis * 1.5 + 4
    ctx-on = on-off cfg.axis.context, true
    # 列高: 平均分配, 但任務很少時不要撐到很高
    n = slots.length or 1
    est-axis = tier-h * (if ctx-on => 2 else 1)
    slot = clamp((H - est-axis) / n, 1, (cfg.row.max-height or 40))
    body-h = slot * slots.length
    @slot = slot
    @bar-h = slot * (1 - clamp(cfg.row.padding ? 0.3, 0, 0.9))

    # 列太密時名字一定擠在一起, 不如整欄不放, 位置讓給長條
    @dense = slot < fs-name * 0.9
    show-names = on-off(cfg.row.names, true) and !@dense
    mn = metric @g.names
    mb = metric @g.names, \bold
    indent = if @grouped => fs-name * 0.8 else 0
    name-max = W * (clamp(cfg.row.max-label-width ? 30, 5, 60) / 100)
    name-w = if !show-names => 0 else Math.min(name-max, Math.max.apply(Math, [0] ++ slots.map (s) ->
      if s.type == \header => mb.w(s.cat) else mn.w(s.item.name) + indent))
    @names = slots.map (s) ->
      text = if s.type == \header => ellipsis(s.cat, name-w, mb.w) else ellipsis(s.item.name, name-w - (if s.indent => indent else 0), mn.w)
      {key: s.key, s, text}
    mn.done!
    mb.done!
    col = if name-w => name-w + fs-name else 0

    # 時間範圍. 只有一個時間點時前後各撐開一點
    ts = items.reduce ((a, b) -> a ++ [b.start, b.end]), []
    [d0, d1] = if ts.length => [Math.min.apply(Math, ts), Math.max.apply(Math, ts)] else [mkdate(2026), mkdate(2027)]
    if d1 - d0 < HOUR =>
      span = if items.some(-> it.prec == \year) => UNIT.year else if items.some(-> it.prec == \month) => UNIT.month else DAY
      [d0, d1] = [d0 - span, d1 + span]
    # 前後留 2% 的空白, 端點的菱形與圓角才不會貼著邊
    pad = (d1 - d0) * 0.02
    [d0, d1] = [d0 - pad, d1 + pad]
    @domain = [d0, d1]

    # 標籤要放得下, 時間軸的右端可能要讓出位置. 範圍決定標籤落在哪, 所以反覆逼近幾次
    @local.build-labels fs-label
    # 菱形以端點為中心, 兩側要留半個菱形, 不然最前 / 最後的里程碑會被切掉
    mr = if items.some(-> it.milestone) => (@bar-h / 2) * (cfg.milestone.size ? 1) * 1.15 else 0
    rpad = 0
    for i from 0 til 3
      @x-range = [col + 2 + mr, (W - rpad - 2 - mr) >? (col + 20)]
      need = @local.place-labels W
      if need <= rpad + 0.5 => break
      rpad = need <? (W * 0.4)
    @x-range = [col + 2 + mr, (W - rpad - 2 - mr) >? (col + 20)]
    @local.place-labels W

    # 刻度
    @local.pick-ticks ctx-on
    tiers = if @ctx-unit => 2 else 1
    axis-h = tier-h * tiers
    @tier-h = tier-h
    top = cfg.axis.position != \bottom
    @body = {y: (if top => axis-h else 0), h: body-h, x: 0, w: W}
    @axis-box = {y: (if top => 0 else body-h), h: axis-h, tiers}
    @W = W
    @show-names = show-names
    @col = col
    @indent = indent

  render: ->
    {cfg, g, slots, body, slot, bar-h, W} = @
    self = @
    zh = /^zh/i.test lng!
    tween = (n, attrs, opt = {}) ~> @anim.tween n, attrs, opt
    one = (root, tag, cls, data, key) ->
      j = join {root, tag, cls, data, key}
      j.exit.map -> it.remove!
      j
    fade = (root, tag, cls, data, key) ->
      j = join {root, tag, cls, data, key}
      j.exit.map -> tween it, {opacity: 0}, {remove: true}
      j
    x = (t) ~> @local.x t
    [x0, x1] = @x-range
    cy = (s) -> body.y + s.pos * slot + slot / 2
    f = ((@binding.name or {}).filter or {}).value
    dimmed = ((cfg.common or {}).subset or {}).opacity
    dimmed = if dimmed? => dimmed else 0.2
    opacity-of = (item) ~>
      o = if item.dim => @legend.opacity! else 1
      if f and !(item.name in f) => o * dimmed else o

    # ---- 斑馬紋
    stripe-on = on-off cfg.row.stripe, false
    sj = one g.stripe, \rect, \stripe, (if stripe-on => slots.filter(-> it.pos % 2) else []), (.key)
    sj.nodes.map (n) ->
      s = n.__data__
      n.setAttribute \fill, \currentColor
      n.setAttribute \fill-opacity, 0.045
      n.setAttribute \pointer-events, \none
      tween n, {x: 0, y: body.y + s.pos * slot, width: W, height: slot}
    # 分組標題列的底色
    hj = one g.stripe, \rect, \header-band, slots.filter(-> it.type == \header), (.key)
    hj.nodes.map (n) ->
      s = n.__data__
      n.setAttribute \fill, \currentColor
      n.setAttribute \fill-opacity, 0.07
      n.setAttribute \pointer-events, \none
      tween n, {x: 0, y: body.y + s.pos * slot, width: W, height: slot}

    # ---- 週末
    days = []
    if on-off(cfg.weekend.show, false) and @tick-step.unit in <[hour day week]> =>
      [d0, d1] = @domain
      t = floor-time d0, \day
      while t < d1 and days.length < 800
        wd = new Date(t).getUTCDay!
        if wd == 0 or wd == 6 => days.push t
        t += DAY
    wj = one g.weekend, \rect, \weekend, days, (-> it)
    wj.nodes.map (n) ->
      t = n.__data__
      a = x(t) >? x0
      b = x(t + DAY) <? x1
      n.setAttribute \x, a
      n.setAttribute \width, (b - a) >? 0
      n.setAttribute \y, body.y
      n.setAttribute \height, body.h
      n.setAttribute \fill, cfg.weekend.color or \currentColor
      n.setAttribute \fill-opacity, cfg.weekend.opacity ? 0.05

    # ---- 格線: 下層刻度一條, 上層的分界加深
    gc = cfg.grid
    grid = if on-off(gc.show, true) => @ticks.map(-> {t: it, major: false}) ++ @ctx-ticks.map(-> {t: it, major: true}) else []
    # 同一個位置只畫一條 ( 上層優先 )
    seen = {}
    grid = grid.reverse!filter(-> if seen[it.t] => false else seen[it.t] = true).filter(-> x(it.t) > x0 + 0.5 and x(it.t) < x1 - 0.5)
    gj = one g.grid, \line, \grid, grid, (.t)
    gj.nodes.map (n) ->
      d = n.__data__
      p = x d.t
      n.setAttribute \x1, p
      n.setAttribute \x2, p
      n.setAttribute \y1, body.y
      n.setAttribute \y2, body.y + body.h
      n.setAttribute \stroke, gc.color or \currentColor
      n.setAttribute \stroke-opacity, (gc.opacity ? 0.12) * (if d.major => 2 else 1)
      n.setAttribute \stroke-width, 1
      if gc.dash => n.setAttribute \stroke-dasharray, "#{gc.dash} #{gc.dash}" else n.removeAttribute \stroke-dasharray

    @local.render-axis!

    # ---- 名稱欄
    nj = fade g.names, \text, \name, (if @show-names => @names else []), (.key)
    nj.enter.map (n) ->
      n.setAttribute \opacity, 0
      n.setAttribute \x, 0
      n.setAttribute \y, cy(n.__data__.s)
    nj.nodes.map (n) ~>
      d = n.__data__
      s = d.s
      n.textContent = d.text
      n.setAttribute \dominant-baseline, \central
      n.setAttribute \fill, \currentColor
      n.setAttribute \font-weight, (if s.type == \header => \bold else '')
      # 列太密時字一定擠在一起, 不如全部不放
      op = if s.type == \header => 1 else opacity-of(s.item)
      tween n, {x: (if s.indent => @indent else 0), y: cy(s), opacity: op}

    # ---- 分組總覽條
    sum-on = @grouped and on-off(cfg.group.summary, true)
    uj = fade g.summary, \path, \summary, (if sum-on => slots.filter(-> it.type == \header) else []), (.key)
    uj.enter.map -> it.setAttribute \opacity, 0
    uj.nodes.map (n) ->
      s = n.__data__
      [a, b] = [x(s.start), x(s.end)]
      h = (bar-h * 0.35) >? 3
      y = cy(s) - h / 2
      # 兩端往下的小勾, 像括號一樣框住底下的任務
      k = h * 0.9
      d = "M#a #{y}H#b V#{y + h + k}L#{b - k} #{y + h}H#{a + k}L#a #{y + h + k}Z"
      tween n, {d, fill: s.color, opacity: 0.75}

    # ---- 任務
    tasks = slots.filter(-> it.type == \task)
    rx = clamp(cfg.bar.radius ? 0.25, 0, 1) * bar-h / 2
    outline = cfg.bar.style == \outline
    prog-on = on-off cfg.progress.show, true
    overlay = cfg.progress.style == \overlay
    bop = cfg.bar.opacity ? 1
    rj = fade g.rows, \g, \task, tasks, (.key)
    rj.enter.map (n) ->
      n.setAttribute \opacity, 0
      n.style.cursor = \pointer
      n.addEventListener \click, (e) -> self.local.toggle-select e, n.__data__.item
    rj.nodes.map (n, i) ~>
      s = n.__data__
      item = s.item
      tween n, {opacity: opacity-of(item)}
      y = cy(s) - bar-h / 2
      [a, b] = [x(item.start), x(item.end)]
      c = item.color
      # 整列的感應區 ( hover 時淡淡地亮起來 )
      one(n, \rect, \hover, [{task: item}]).nodes.map (m) ->
        m.setAttribute \x, 0
        m.setAttribute \y, body.y + s.pos * slot
        m.setAttribute \width, W
        m.setAttribute \height, slot
        m.setAttribute \fill, \currentColor
        m.setAttribute \fill-opacity, 0
      has-prog = prog-on and item.progress? and !item.milestone
      bj = one n, \rect, \bar, (if item.milestone => [] else [{task: item}])
      bj.enter.map (m) ->
        m.setAttribute \x, a
        m.setAttribute \width, 0
        m.setAttribute \y, y
        m.setAttribute \height, bar-h
      bj.nodes.map (m) ->
        # fill 樣式的進度: 沒完成的部分變淡
        fo = if outline => 0.15 else if has-prog and !overlay => 0.35 else 1
        tween m, {
          x: a, y, width: (b - a) >? 1, height: bar-h, rx: rx, ry: rx
          fill: c, "fill-opacity": fo * bop
          stroke: (if outline => c else \none), "stroke-width": (if outline => 1.5 else 0), "stroke-opacity": bop
        }
      # 進度: fill 是裁在長條形狀裡的實心一段; overlay 是長條中間一條較深的細條
      id = "#{self.uid}-#{i}"
      cj = one n, \clipPath, null, (if has-prog and !overlay => [0] else [])
      cj.nodes.map (m) ->
        m.setAttribute \id, id
        r = one(m, \rect, null, [0]).nodes.0
        <[x y width height rx ry]>.map (k) -> r.setAttribute k, {x: a, y, width: (b - a) >? 1, height: bar-h, rx, ry: rx}[k]
      pj = one n, \rect, \prog, (if has-prog => [{task: item}] else [])
      pj.enter.map (m) ->
        m.setAttribute \x, a
        m.setAttribute \width, 0
      pj.nodes.map (m) ->
        w = (b - a) * item.progress
        if overlay =>
          h = (bar-h * 0.22) >? 2
          m.removeAttribute \clip-path
          # 跟長條同色系的深淺看不出來, 改用跟長條對比的黑或白, 放在長條下緣, 讓出中間給標籤
          ink = ink-on c
          inset = (bar-h - h) * 0.12
          tween m, {x: a, y: y + bar-h - h - inset, width: w, height: h, rx: h / 2, ry: h / 2, fill: ink, "fill-opacity": (if ink == \#fff => 0.7 else 0.45) * bop}
        else
          m.setAttribute \clip-path, "url(\##id)"
          tween m, {x: a, y, width: w, height: bar-h, rx: 0, ry: 0, fill: c, "fill-opacity": bop}
      # 里程碑: 菱形
      mj = one n, \path, \milestone, (if item.milestone => [{task: item}] else [])
      r = (bar-h / 2) * (cfg.milestone.size ? 1) * 1.15
      mj.enter.map (m) -> m.setAttribute \transform, "translate(#a,#{cy s}) scale(0.01)"
      mj.nodes.map (m) ->
        m.setAttribute \d, "M0 #{-r}L#r 0L0 #r L#{-r} 0Z"
        mc = if is-auto(cfg.milestone.color) => c else cfg.milestone.color
        tween m, {transform: "translate(#a,#{cy s}) scale(1)", fill: mc, "fill-opacity": bop}

    # ---- 標籤
    lab-color = cfg.label.color
    @labels.filter(-> it.where).map (d) -> d.y = cy d.slot
    lj = fade g.label, \text, \label, @labels.filter(-> it.where), (.key)
    lj.enter.map (n) ->
      d = n.__data__
      n.setAttribute \x, d.x
      n.setAttribute \y, d.y
      n.setAttribute \opacity, 0
    lj.nodes.map (n) ->
      d = n.__data__
      n.textContent = d.text
      n.setAttribute \dominant-baseline, \central
      n.setAttribute \text-anchor, d.anchor
      n.setAttribute \pointer-events, \none
      fill = if !is-auto(lab-color) => lab-color
      # fill 樣式的進度: 字落在變淡的那一段時, 底色接近背景, 用文字顏色
      else if d.solid => ink-on(d.item.color)
      else \currentColor
      tween n, {x: d.x, y: d.y, opacity: opacity-of(d.item), fill}

    # ---- 今天
    tj = one g.today, \g, \marker, (if (tt = @local.today!)? and tt >= @domain.0 and tt <= @domain.1 => [tt] else [])
    tj.nodes.map (n) ~>
      p = x n.__data__
      col = cfg.today.color or \#e5534b
      lj = one(n, \line, null, [0]).nodes.0
      lj.setAttribute \x1, p
      lj.setAttribute \x2, p
      lj.setAttribute \y1, body.y
      lj.setAttribute \y2, body.y + body.h
      lj.setAttribute \stroke, col
      lj.setAttribute \stroke-width, 1.5
      # 標示貼在時間軸與各列的交界, 在軸那一側
      txt = cfg.today.text or tr(\today)
      fs = parseFloat(g.axis.style.fontSize) or 11
      tn = one(n, \text, null, [0]).nodes.0
      tn.textContent = txt
      tn.setAttribute \font-size, fs
      tn.setAttribute \fill, \#fff
      tn.setAttribute \text-anchor, \middle
      tn.setAttribute \dominant-baseline, \central
      w = tn.getComputedTextLength! + fs * 0.8
      h = fs * 1.4
      top = cfg.axis.position != \bottom
      ty = if top => body.y - h else body.y + body.h
      tx = clamp(p - w / 2, x0, W - w)
      rn = one(n, \rect, null, [0]).nodes.0
      n.insertBefore rn, tn
      <[x y width height rx]>.map (k) -> rn.setAttribute k, {x: tx, y: ty, width: w, height: h, rx: 2}[k]
      rn.setAttribute \fill, col
      tn.setAttribute \x, tx + w / 2
      tn.setAttribute \y, ty + h / 2

    @legend.render!

  # 這張圖自己的工具方法. `local` 是核心保留給圖表的位置, 建構時會綁到實例上, 呼叫端寫 `@local.xxx()`
  local:
    x: (t) ->
      [d0, d1] = @domain
      [a, b] = @x-range
      a + (t - d0) / ((d1 - d0) or 1) * (b - a)

    today: ->
      c = @cfg.today
      if !on-off(c.show, false) => return null
      if c.date and (p = parse-time c.date) => return p.t
      d = new Date!
      mkdate d.getFullYear!, d.getMonth!, d.getDate!, d.getHours!, d.getMinutes!

    # 起訖日期的文字 ( 標籤與提示框 ). short: 寫在長條旁的標籤, 沒指定格式時省略年份, 不然一條標籤比長條還長
    dates-text: (item, short) ->
      l = lng!
      zh = /^zh/i.test l
      pat = @cfg.time.date-format or (if short and item.prec == \day => (if zh => "M/D" else "MMM D")
      else if short and item.prec == \time => (if zh => "M/D HH:mm" else "MMM D HH:mm")
      else date-pattern(item.prec, zh))
      s = fmt-date item.start, pat, l
      if item.milestone => return s
      # 結束日算在內時, 顯示的是最後一天 ( 不是隔天 0 點 )
      e = if item.e and item.e.prec != \time and on-off(@cfg.time.inclusive-end, true) => item.e.t else item.end
      "#s – #{fmt-date e, pat, l}"

    # 每個任務的標籤文字與寬度 ( 位置等時間軸定下來才算 )
    build-labels: (fs) ->
      cfg = @cfg
      l = lng!
      @labels = []
      if !on-off(cfg.label.show, true) => return
      m = metric @g.label
      has-prog = @items.some -> it.progress?
      @items.map (item) ~>
        content = cfg.label.content or \auto
        # 里程碑沒有長度也沒有進度可言, 這兩種改寫日期
        if item.milestone and content in <[progress duration]> => content = \dates
        text = switch content
        | \name => item.name
        | \dates => @local.dates-text item, true
        | \progress => (if item.progress? => "#{Math.round(item.progress * 100)}%" else '')
        | \duration => duration-text(item.start, item.end, item.prec, l)
        | otherwise =>
          if item.milestone => @local.dates-text item, true
          else if has-prog => (if item.progress? => "#{Math.round(item.progress * 100)}%" else '')
          else duration-text(item.start, item.end, item.prec, l)
        if !text => return
        @labels.push {key: item.key, item, text, w: m.w(text), h: m.h}
      m.done!

    # 依目前的時間範圍放標籤, 回傳右邊還需要多少空間
    place-labels: (W) ->
      pos = @cfg.label.position or \auto
      [x0, x1] = @x-range
      top = @cfg.axis.position != \bottom
      need = 0
      slot-of = {}
      @slots.map -> if it.type == \task => slot-of[it.key] = it
      # 繪圖區頂端 ( 軸高還沒定, 先不加, render 前會再算一次 y )
      @labels.map (d) ~>
        item = d.item
        [a, b] = [@local.x(item.start), @local.x(item.end)]
        r = if item.milestone => (@bar-h / 2) * (@cfg.milestone.size ? 1) * 1.15 else 0
        pad = (@bar-h * 0.3) >? 4
        # 長條比字矮時字寫不進去; 列比字矮時寫在外面也會壓到別列, 整個不寫
        fits = !item.milestone and (b - a) >= d.w + pad * 2 and @bar-h >= d.h * 0.95
        if @slot < d.h * 0.95 => d.where = null; return
        right = b + r + GAP + d.w <= W
        left = a - r - GAP - d.w >= x0
        d.where = if pos != \outside and fits => \inside
        else if pos == \inside => null
        else if right => \right
        else if left => \left
        else \right
        if d.where == \right => need >?= (b + r + GAP + d.w) - W
        [d.x, d.anchor] = switch d.where
        | \inside => [a + pad, \start]
        | \left => [a - r - GAP, \end]
        | otherwise => [b + r + GAP, \start]
        d.slot = slot-of[item.key]
        p = if @cfg.progress.style != \overlay and on-off(@cfg.progress.show, true) and item.progress? => item.progress else 1
        # 字底下是不是實心的顏色: fill 樣式看進度有沒有蓋過字; outline 只有進度那一段是實心的
        covered = (b - a) * p >= pad + d.w
        outline = @cfg.bar.style == \outline
        part = @cfg.progress.style != \overlay and on-off(@cfg.progress.show, true) and item.progress?
        d.solid = d.where == \inside and covered and (!outline or part)
      need >? 0

    # 挑刻度間距: 標籤寫得下的最密的那一種
    pick-ticks: (ctx-on) ->
      cfg = @cfg
      l = lng!
      [d0, d1] = @domain
      [x0, x1] = @x-range
      px = (x1 - x0) / ((d1 - d0) or 1)
      ws = if cfg.time.week-start == \sunday => 0 else 1
      m = metric @g.axis
      # 資料只寫到年 / 月時, 不要出現比它還細的刻度
      fine = Math.max.apply Math, [0] ++ @items.map(-> PREC[it.prec])
      allowed = [<[year]>, <[month year]>, <[day week month year]>, <[hour day week month year]>][fine]
      gen = (s) ->
        ret = []
        t = floor-time d0, s.unit, s.step, ws
        while t <= d1 and ret.length < 2000
          if t >= d0 => ret.push t
          t = add-time t, s.unit, s.step
        ret
      fmt = (t, s, ctx) -> if cfg.axis.format => fmt-date(t, cfg.axis.format, l) else tick-text(t, s, ctx, l)
      chosen = null
      for s in STEPS
        if !(s.unit in allowed) => continue
        step-px = UNIT[s.unit] * s.step * px
        if step-px < 12 => continue
        ctx = ctx-on and !!CONTEXT[s.unit]
        ts = gen s
        w = Math.max.apply Math, [0] ++ ts.slice(0, 60).map(-> m.w fmt(it, s, ctx))
        # 寫在區間中間的標籤只要放得進一格; 寫在刻度上的左右各佔一半, 也是一格
        if step-px >= w + m.h * 0.9 => chosen = s; break
      chosen = chosen or STEPS[* - 1]
      @tick-step = chosen
      @ctx-unit = if ctx-on and CONTEXT[chosen.unit] => CONTEXT[chosen.unit] else null
      ctx = !!@ctx-unit
      @ticks = gen chosen
      # 區間型的標籤: 從 d0 之前的那一格算起, 第一格只露出一部分也要標
      first = floor-time d0, chosen.unit, chosen.step, ws
      @tick-labels = [first] ++ @ticks.filter(-> it != first)
      @tick-labels = @tick-labels.map (t) ->
        {t, text: fmt(t, chosen, ctx), w: m.w(fmt(t, chosen, ctx))}
      @ctx-ticks = if !@ctx-unit => [] else gen({unit: @ctx-unit, step: 1})
      if @ctx-unit =>
        first = floor-time d0, @ctx-unit, 1, ws
        @ctx-labels = ([first] ++ @ctx-ticks.filter(~> it != first)).map (t) ~>
          text = context-text t, @ctx-unit, l
          {t, text, w: m.w(text)}
      else @ctx-labels = []
      @axis-fh = m.h
      m.done!

    render-axis: ->
      {cfg, g, W, tier-h, axis-box, body} = @
      [x0, x1] = @x-range
      [d0, d1] = @domain
      x = (t) ~> @local.x t
      top = cfg.axis.position != \bottom
      tiers = axis-box.tiers
      s = @tick-step
      # 每一層文字的 y ( 中線 ). 下層 ( 細的刻度 ) 一律貼著各列
      lower-y = if top => axis-box.y + axis-box.h - tier-h / 2 else axis-box.y + tier-h / 2
      upper-y = if top => axis-box.y + tier-h / 2 else axis-box.y + tier-h * 1.5
      one = (tag, cls, data, key) ->
        j = join {root: g.axis, tag, cls, data, key}
        j.exit.map -> it.remove!
        j
      # 軸與各列的交界線
      base-y = if top => body.y else body.y + body.h
      bj = one \line, \baseline, [0]
      bj.nodes.map (n) ->
        <[x1 x2 y1 y2]>.map (k) -> n.setAttribute k, {x1: x0, x2: W, y1: base-y, y2: base-y}[k]
        n.setAttribute \stroke, \currentColor
        n.setAttribute \stroke-opacity, 0.35
      # 下層刻度線: 短短一截
      tk = @ticks.filter(-> x(it) >= x0 - 0.5 and x(it) <= x1 + 0.5)
      kj = one \line, \tick, tk, (-> it)
      kj.nodes.map (n) ->
        p = x n.__data__
        len = 4
        <[x1 x2 y1 y2]>.map (k) -> n.setAttribute k, {x1: p, x2: p, y1: base-y, y2: (if top => base-y - len else base-y + len)}[k]
        n.setAttribute \stroke, \currentColor
        n.setAttribute \stroke-opacity, 0.35
      # 下層標籤. 區間型的寫在看得到的那一段中間, 放不下就不寫
      labels = []
      @tick-labels.map (d, i) ~>
        if s.center =>
          nt = add-time d.t, s.unit, s.step
          a = x(d.t) >? x0
          b = x(nt) <? x1
          if b - a < d.w + 4 => return
          labels.push {key: d.t, text: d.text, x: (a + b) / 2, anchor: \middle}
        else
          p = x d.t
          if d.t < d0 or p - d.w / 2 < x0 - 2 or p + d.w / 2 > W => return
          labels.push {key: d.t, text: d.text, x: p, anchor: \middle}
      # 刻度上的標籤太擠時隔一個寫一個
      if !s.center =>
        gap = @axis-fh * 0.6
        kept = []
        labels.map (l) ~>
          w = @tick-labels.find(-> it.t == l.key).w
          prev = kept[* - 1]
          if prev and (l.x - w / 2) < (prev.x + prev.w / 2 + gap) => return
          kept.push(l <<< {w})
        labels = kept
      # 今天的標示蓋在下層標籤上, 被蓋到的標籤不寫
      if (tt = @local.today!)? and tt >= d0 and tt <= d1 =>
        p = x tt
        fs = parseFloat(g.axis.style.fontSize) or 11
        hw = ((cfg.today.text or tr(\today)).length * fs * 0.6 + fs * 0.8) / 2 + 4
        m = metric g.axis
        labels = labels.filter (l) -> w = m.w(l.text) / 2; l.x + w < p - hw or l.x - w > p + hw
        m.done!
      lj = one \text, \tick-label, labels, (.key)
      lj.nodes.map (n) ->
        d = n.__data__
        n.textContent = d.text
        n.setAttribute \x, d.x
        n.setAttribute \y, lower-y
        n.setAttribute \text-anchor, d.anchor
        n.setAttribute \dominant-baseline, \central
        n.setAttribute \fill, \currentColor
        n.setAttribute \fill-opacity, 0.8
      # 上層: 每段的名稱靠左寫, 第一段只露出一部分時寫在看得到的起點 ( 跟著畫面黏著 )
      ups = []
      @ctx-labels.map (d) ~>
        nt = add-time d.t, @ctx-unit, 1
        a = x(d.t) >? x0
        b = x(nt) <? x1
        if b - a < d.w + 8 => return
        ups.push {key: d.t, text: d.text, x: a + 4}
      uj = one \text, \ctx-label, ups, (.key)
      uj.nodes.map (n) ->
        d = n.__data__
        n.textContent = d.text
        n.setAttribute \x, d.x
        n.setAttribute \y, upper-y
        n.setAttribute \dominant-baseline, \central
        n.setAttribute \fill, \currentColor
        n.setAttribute \font-weight, \bold
      # 上層的分界線, 跨過上層那一格
      seps = @ctx-ticks.filter(-> x(it) > x0 + 0.5 and x(it) < x1 - 0.5)
      sj = one \line, \ctx-sep, seps, (-> it)
      sj.nodes.map (n) ->
        p = x n.__data__
        [ya, yb] = if top => [axis-box.y + 2, base-y] else [base-y, axis-box.y + axis-box.h - 2]
        <[x1 x2 y1 y2]>.map (k) -> n.setAttribute k, {x1: p, x2: p, y1: ya, y2: yb}[k]
        n.setAttribute \stroke, \currentColor
        n.setAttribute \stroke-opacity, 0.25

    # 長條的選取: 單擊只選這一個, shift 增刪, 再點一次選到只剩自己的那個就清空 ( 同 pie )
    toggle-select: (evt, item) ->
      if !item => return
      ks = [item.name]
      vs = (((@binding.name or {}).filter or {}).value or []).slice!
      vs = if evt and evt.shiftKey =>
        if ks.every(-> it in vs) => vs.filter (-> !(it in ks)) else vs ++ ks.filter(-> !(it in vs))
      else if vs.length == ks.length and ks.every(-> it in vs) => []
      else ks
      @filter {name: (if vs.length => {type: \index, value: vs} else undefined)}, true
