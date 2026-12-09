# gantt 的 test case ( @makechart/viewer 的 mctest )
b = (o) -> Object.fromEntries [[k, {key: v}] for k, v of o]

project = (o = {}) ->
  rows = [
    ["Kickoff", "Plan", "2026-01-05", "", 100]
    ["Requirements", "Plan", "2026-01-05", "2026-01-16", 100]
    ["User research", "Plan", "2026-01-12", "2026-01-23", 100]
    ["Wireframes", "Design", "2026-01-19", "2026-01-30", 100]
    ["Visual design", "Design", "2026-01-26", "2026-02-13", 80]
    ["Design review", "Design", "2026-02-16", "", 0]
    ["Frontend", "Build", "2026-02-02", "2026-03-13", 55]
    ["Backend", "Build", "2026-02-02", "2026-03-06", 70]
    ["Integration", "Build", "2026-03-02", "2026-03-20", 20]
    ["QA", "Build", "2026-03-16", "2026-03-31", 0]
    ["Launch", "Build", "2026-04-01", "", 0]
  ]
  if o.n => rows = rows.slice 0, o.n
  raw: rows.map (r) -> {task: r.0, phase: r.1, start: r.2, end: r.3, progress: r.4}
  binding: (b {name: \task, start: \start, end: \end}) <<< (if o.nocat => {} else b {category: \phase}) <<< (if o.noprog => {} else b {progress: \progress})

history = ->
  raw: [
    ["Qin", -221, -206], ["Han", -206, 220], ["Three Kingdoms", 220, 280], ["Jin", 266, 420]
    ["Northern & Southern", 420, 589], ["Sui", 581, 618], ["Tang", 618, 907], ["Five Dynasties", 907, 979]
    ["Song", 960, 1279], ["Yuan", 1271, 1368], ["Ming", 1368, 1644], ["Qing", 1644, 1912]
  ].map -> {dynasty: it.0, start: it.1, end: it.2}
  binding: b name: \dynasty, start: \start, end: \end

schedule = ->
  raw: [
    ["Registration", "Social", "2026-05-12 08:30", "2026-05-12 09:30"]
    ["Opening keynote", "Talk", "2026-05-12 09:30", "2026-05-12 10:30"]
    ["Workshop A", "Workshop", "2026-05-12 11:00", "2026-05-12 13:00"]
    ["Panel", "Talk", "2026-05-12 14:00", "2026-05-12 15:30"]
    ["Workshop B", "Workshop", "2026-05-12 15:45", "2026-05-12 17:45"]
    ["Reception", "Social", "2026-05-12 18:30", "2026-05-12 21:00"]
    ["Day 2 keynote", "Talk", "2026-05-13 09:00", "2026-05-13 10:00"]
    ["Hackathon", "Workshop", "2026-05-13 10:00", "2026-05-13 16:00"]
    ["Awards", "Talk", "2026-05-13 16:30", ""]
  ].map -> {session: it.0, type: it.1, start: it.2, end: it.3}
  binding: b name: \session, category: \type, start: \start, end: \end

# 只寫到月的路線圖, 進度寫成百分比字串
roadmap = ->
  raw: [
    ["Search", "2026-01", "2026-03", "100%"], ["Mobile app", "2026-02", "2026-06", "60%"]
    ["Billing v2", "2026-04", "2026-07", "25%"], ["Dark mode", "2026-07", "2026-07", ""]
    ["API v3", "2026-08", "2026-12", "0%"]
  ].map -> {feature: it.0, from: it.1, to: it.2, done: it.3}
  binding: b name: \feature, start: \from, end: \to, progress: \done

# 各種日期寫法: 斜線、中文、ISO 帶時區、試算表序號、只有結束
formats = ->
  raw: [
    {n: "slash", s: "2026/03/02", e: "2026/03/10"}
    {n: "中文日期", s: "2026年3月5日", e: "2026年3月20日"}
    {n: "iso tz", s: "2026-03-08T00:00:00Z", e: "2026-03-15T12:00:00+08:00"}
    {n: "serial", s: 46090, e: 46100}
    {n: "end only", s: "", e: "2026-03-25"}
    {n: "bad", s: "not a date", e: "??"}
  ]
  binding: b name: \n, start: \s, end: \e

# 很多列: 固定種子
dense = ->
  r = mctest.random 7
  raw: [0 til 40].map (i) ->
    s = Math.floor(r! * 120)
    d = 3 + Math.floor(r! * 30)
    day = (n) -> new Date(Date.UTC(2026, 0, 1) + n * 864e5).toISOString!slice 0, 10
    {name: "Task #{i + 1}", cat: "C#{1 + Math.floor(r! * 4)}", start: day(s), end: day(s + d)}
  binding: b name: \name, category: \cat, start: \start, end: \end

click = (sel, opt = {}) -> (c, ctx) ->
  n = ctx.root.querySelectorAll(sel)[opt.idx or 0]
  n.dispatchEvent new MouseEvent(\click, {bubbles: true, shift-key: !!opt.shift})

mctest.suite do
  # clipPath 的 id 每次都不一樣
  normalize: [[/gantt-[a-z0-9]+/g, 'gantt-ID']]
  size: [640, 400]
  data:
    project: project!
    noprog: project noprog: true
    nocat: project nocat: true, noprog: true
    history: history!
    schedule: schedule!
    roadmap: roadmap!
    formats: formats!
    dense: dense!
    one: project n: 2, nocat: true
  cases:
    * name: "project", data: \project
    * name: "noprog", data: \noprog
    * name: "nocat", data: \nocat
    * name: "history", data: \history, config: {time: {inclusive-end: false}}
    * name: "schedule", data: \schedule
    * name: "roadmap", data: \roadmap
    * name: "formats", data: \formats
    * name: "dense", data: \dense
    * name: "one", data: \one
    * name: "group", data: \project, config: {group: {enabled: true}}
    * name: "group-nosummary", data: \project, config: {group: {enabled: true, summary: false}, row: {stripe: true}}
    * name: "sort-start", data: \dense, config: {sort: {field: \start}}
    * name: "sort-duration-desc", data: \project, config: {sort: {field: \duration, dir: \desc}}
    * name: "label-inside", data: \noprog, config: {label: {position: \inside, content: \name}}
    * name: "label-outside", data: \noprog, config: {label: {position: \outside}}
    * name: "label-dates", data: \project, config: {label: {content: \dates}, time: {date-format: "M/D"}}
    * name: "label-off", data: \project, config: {label: {show: false}}
    * name: "progress-overlay", data: \project, config: {progress: {style: \overlay}}
    * name: "progress-off", data: \project, config: {progress: {show: false}}
    * name: "axis-bottom", data: \project, config: {axis: {position: \bottom}}
    * name: "axis-nocontext", data: \project, config: {axis: {context: false}}
    * name: "axis-format", data: \project, config: {axis: {format: "MM/DD", context: false}}
    * name: "today", data: \project, config: {today: {show: true, date: "2026-02-20"}}
    * name: "today-bottom", data: \project, config: {today: {show: true, date: "2026-02-20", text: "Now"}, axis: {position: \bottom}}
    * name: "weekend", data: \project, config: {weekend: {show: true}}
    * name: "outline", data: \project, config: {bar: {style: \outline}}
    * name: "single-color", data: \project, config: {bar: {color: \#555555}}
    * name: "names-off", data: \project, config: {row: {names: false}, label: {content: \name}}
    * name: "legend-bottom", data: \project, config: {legend: {position: \bottom}}
    * name: "inclusive-off", data: \project, config: {time: {inclusive-end: false}}
    * name: "radius-1", data: \noprog, config: {bar: {radius: 1}, row: {padding: 0.5}}
    * name: "update", data: \project, steps: (c) -> d = schedule!; c.set-raw d.raw, d.binding
    * name: "click", data: \project
      steps:
        * click 'rect.bar', idx: 2
        * click 'rect.bar', idx: 4, shift: true
        * (c) ->
            v = ((c.binding.name or {}).filter or {}).value
            if JSON.stringify(v) != JSON.stringify(["Wireframes", "Frontend"]) => throw new Error("filter: #{JSON.stringify v}")
    * name: "click-twice", data: \project
      steps:
        * click 'rect.bar', idx: 2
        * click 'rect.bar', idx: 2
        * (c) -> if ((c.binding.name or {}).filter) => throw new Error("filter should be cleared")
    # 提示框: 起訖日期 ( 結束日算在內, 寫最後一天 ), 長度與進度
    * name: "hover", data: \project
      steps: (c, ctx) ->
        ctx.root.querySelectorAll('rect.bar')[3].dispatchEvent new MouseEvent(\mousemove, {bubbles: true, clientX: 300, clientY: 200})
        txt = c.tip.tip.textContent
        if !/2026-01-26 – 2026-02-13/.test(txt) or !/19 days/.test(txt) or !/80%/.test(txt) => throw new Error("tip: #txt")
    * name: "legend-hide", data: \project
      steps: (c) ->
        c.legend.select <[Plan Build]>
        c.resize!; c.render!

# 小尺寸
mctest.suite do
  # clipPath 的 id 每次都不一樣
  normalize: [[/gantt-[a-z0-9]+/g, 'gantt-ID']]
  size: [320, 240]
  data: {project: project!, history: history!, schedule: schedule!}
  cases:
    * name: "small-project", data: \project
    * name: "small-history", data: \history
    * name: "small-schedule", data: \schedule

# 樣式預設集 ( mod.styles ): 直接拿 mod 裡的 config 套, 跟網站一樣只合併部分設定
style = (id) -> (c) ->
  c.config c.mod.styles.find(-> it.id == id).config
  c.resize!
  c.render!
mctest.suite do
  # clipPath 的 id 每次都不一樣
  normalize: [[/gantt-[a-z0-9]+/g, 'gantt-ID']]
  size: [640, 400]
  data: {project: project!}
  cases: <[default timeline grouped classic outline minimal]>.map (id) ->
    name: "style-#id", data: \project, steps: [style(id)]

# 範例資料 ( mod.sample ): 每一組、兩種語言都要畫得出來
mctest.suite do
  # clipPath 的 id 每次都不一樣
  normalize: [[/gantt-[a-z0-9]+/g, 'gantt-ID']]
  size: [640, 400]
  data: {project: project!}
  cases: [[i, l] for l in <[en zh-TW]> for i in [0 1 2]].map ([i, l]) ->
    name: "sample-#l-#i", data: \project
    steps: (c) ->
      s = c.mod.sample {idx: i, lng: l}
      if s.cfg => c.config s.cfg
      c.set-raw s.raw, s.binding
